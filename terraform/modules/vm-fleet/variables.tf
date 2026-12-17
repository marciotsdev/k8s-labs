variable "proxmox_node" {
  type    = string
  default = "pve"
}

variable "template_vm_id" {
  type    = number
  default = 9000
}

variable "network_bridge" {
  type    = string
  default = "vmbr0"
}

variable "gateway" {
  type        = string
  description = "Network gateway for the cloned VMs, e.g. 192.168.1.1"
}

variable "datastore_id" {
  type    = string
  default = "local-lvm"
}

variable "ssh_public_key_path" {
  type        = string
  description = "Path to the SSH public key injected into cloned VMs via cloud-init, e.g. ~/.ssh/id_ed25519.pub"
}

variable "vm_user" {
  type    = string
  default = "ubuntu"
}

variable "vms" {
  description = "Map of VMs to create by cloning a base template. Optional fields default to the fleet standard."
  type = map(object({
    vm_id  = number
    ip     = string
    cores  = number
    memory = number
    disk   = number

    # Minimo do balloon device (memory.floating da API Proxmox) -- sem isso
    # (floating == dedicated, ou balloon=0), o QEMU aloca "memory" de forma
    # fixa assim que o guest toca essas paginas (cache de pagina do Linux
    # enche RAM livre por padrao), e o host nunca reave essa RAM mesmo que
    # o guest reporte quase tudo como cache reclamavel. Default e metade de
    # "memory" -- da pro host reclamar RAM ociosa sem arriscar o guest
    # realmente precisar e nao ter (achado em 2026-11-14, host do Proxmox
    # ficou indisponivel com RAM pinada em VMs que so usavam cache).
    memory_floating = optional(number)

    sockets        = optional(number, 1)
    cpu_type       = optional(string, "host")
    tags           = optional(list(string), ["lab"])
    on_boot        = optional(bool, false)
    template_vm_id = optional(number)
    datastore_id   = optional(string)
    disk_interface = optional(string, "scsi0")
    nic_firewall   = optional(bool, false)
    cloudinit      = optional(bool, true)
    ssh_keys       = optional(list(string))
    dns_servers    = optional(list(string))
    agent_enabled  = optional(bool, false)
    description    = optional(string)
    scsi_hardware  = optional(string, "virtio-scsi-pci")

    # Instala o qemu-guest-agent via cloud-init (vendor-data) no primeiro
    # boot, antes mesmo do Ansible rodar -- resolve o "Still creating..."
    # de 10+ min que agent_enabled=true causa quando o template nao tem o
    # agente pre-instalado (achado real, 2026-12-17: o provider fica
    # esperando um agente que so vai existir depois do primeiro playbook).
    # Default false de proposito -- opt-in, zero risco nas VMs ja
    # provisionadas sem essa flag.
    cloudinit_install_agent = optional(bool, false)

    # Discos adicionais alem do disco de SO (scsi0) -- usado pelo Longhorn
    # (precisa de um disco dedicado, nao compartilhado com o SO/containerd,
    # pra nao competir I/O no mesmo device). Interface default encadeia
    # scsi1, scsi2... na ordem da lista se nao especificada.
    extra_disks = optional(list(object({
      size         = number
      datastore_id = optional(string)
      interface    = optional(string)
    })), [])
  }))
}
