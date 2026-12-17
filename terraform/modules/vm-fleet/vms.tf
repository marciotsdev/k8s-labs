# Snippet de cloud-init (vendor-data) que instala o qemu-guest-agent no
# primeiro boot -- resolve o "Still creating..." de 10+ min que
# agent.enabled=true causa quando o template clonado nao tem o agente
# pre-instalado (o provider fica esperando um agente que so vai existir
# depois do primeiro playbook do Ansible). So criado se alguma VM da
# fleet optar via cloudinit_install_agent=true (opt-in, default false --
# zero risco nas VMs ja provisionadas sem essa flag). Precisa do content
# type "snippets" habilitado no storage "local" (unico storage do lab
# baseado em diretorio -- DATA/data02-thin/local-lvm sao LVM puro, nao
# guardam arquivo solto) e do bloco ssh{} no provider (a API do Proxmox
# nao aceita upload de snippet, so SSH direto no node).
resource "proxmox_virtual_environment_file" "qemu_guest_agent" {
  count = anytrue([for v in var.vms : v.cloudinit_install_agent]) ? 1 : 0

  content_type = "snippets"
  datastore_id = "local"
  node_name    = var.proxmox_node

  source_raw {
    data = <<-EOF
      #cloud-config
      package_update: true
      packages:
        - qemu-guest-agent
      runcmd:
        - systemctl enable --now qemu-guest-agent
    EOF

    file_name = "qemu-guest-agent-vendor-data.yaml"
  }
}

resource "proxmox_virtual_environment_vm" "this" {
  for_each = var.vms

  name          = each.key
  node_name     = var.proxmox_node
  vm_id         = each.value.vm_id
  tags          = each.value.tags
  on_boot       = each.value.on_boot
  description   = each.value.description
  scsi_hardware = each.value.scsi_hardware

  clone {
    vm_id = coalesce(each.value.template_vm_id, var.template_vm_id)
    full  = true
  }

  agent {
    enabled = each.value.agent_enabled
  }

  cpu {
    cores   = each.value.cores
    sockets = each.value.sockets
    type    = each.value.cpu_type
  }

  memory {
    dedicated = each.value.memory
    # floating < dedicated habilita o balloon device (floating = minimo
    # garantido ao guest, dedicated = teto). Sem isso o host nao reclama RAM
    # ociosa do guest -- ver comentario em variables.tf.
    floating = coalesce(each.value.memory_floating, floor(each.value.memory / 2))
  }

  disk {
    datastore_id = coalesce(each.value.datastore_id, var.datastore_id)
    interface    = each.value.disk_interface
    size         = each.value.disk
    # "ignore" (default do provider) nunca repassa TRIM do guest pro pool
    # thin do Proxmox -- dado apagado dentro da VM fica preso como bloco
    # "alocado" pra sempre, mesmo sem uso real. Isso encheu o local-lvm de
    # verdade (100% de dados reais) e derrubou 3 VMs com io-error em
    # 2026-11-23 (achado no k8s-ci-w1, que acumulava builds do Buildah).
    # "on" repassa o TRIM -- ainda assim precisa rodar `fstrim` (ou ter
    # fstrim.timer ativo) dentro do guest pra devolver o espaço de verdade.
    discard = "on"
  }

  dynamic "disk" {
    for_each = { for idx, d in each.value.extra_disks : idx => d }
    content {
      datastore_id = coalesce(disk.value.datastore_id, each.value.datastore_id, var.datastore_id)
      interface    = coalesce(disk.value.interface, "scsi${disk.key + 1}")
      size         = disk.value.size
      discard      = "on"
    }
  }

  network_device {
    bridge   = var.network_bridge
    firewall = each.value.nic_firewall
  }

  dynamic "initialization" {
    for_each = each.value.cloudinit ? [1] : []
    content {
      datastore_id = coalesce(each.value.datastore_id, var.datastore_id)

      ip_config {
        ipv4 {
          address = each.value.ip
          gateway = var.gateway
        }
      }

      dynamic "dns" {
        for_each = each.value.dns_servers != null ? [1] : []
        content {
          servers = each.value.dns_servers
        }
      }

      user_account {
        username = var.vm_user
        keys     = coalesce(each.value.ssh_keys, [trimspace(file(pathexpand(var.ssh_public_key_path)))])
      }

      vendor_data_file_id = each.value.cloudinit_install_agent ? proxmox_virtual_environment_file.qemu_guest_agent[0].id : null
    }
  }

  operating_system {
    type = "l26"
  }

  serial_device {
    device = "socket"
  }

  lifecycle {
    ignore_changes = [started, clone]
  }
}
