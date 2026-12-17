gateway             = "192.168.15.1"
ssh_public_key_path = "~/.ssh/homelab_ed25519.pub"

# vm_id 2025, IP .74: proximo livre acima de toda a frota existente
# (k8s-labs 2018-2020/.67-.69, platform-ci 2021/2023/2024/.70/.72/.73,
# platform-backstage 2022/.71).
vms = {
  semaphore-ui = {
    # VM dedicada pra orquestracao de infra (Ansible/Terraform via UI) --
    # deliberadamente fora de qualquer cluster k3s, pra nao competir por
    # recursos nem compartilhar blast radius com o que ela ajuda a gerenciar.
    vm_id         = 2025
    ip            = "192.168.15.74/24"
    cores         = 2
    memory        = 4096
    disk          = 40
    # Migrado pro data02-thin em 2026-11-23 -- junta com os utilitarios
    # leves nesse pool, fora do pve.
    # 2026-12-08: migrada pro DATA via qm move-disk ao vivo (disco fisico
    # degradando) -- sincroniza so a declaracao, ja aplicado.
    datastore_id  = "DATA"
    tags          = ["lab", "ops"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }

  # vm_id 2042, IP .91: proximo livre (mongodb-shared ocupou ate .90 em
  # 16/12). VM generica pra qualquer servico via Docker que precise ficar
  # fora de qualquer cluster k3s -- nao dedicada a um unico uso. Primeiro
  # ocupante: CoreDNS (zona lab.local), decisao de 17/12 -- deliberadamente
  # fora do k8s-tools pra nao amarrar a resolucao de nome do lab inteiro a
  # saude de um cluster k8s (ja tivemos incidentes reais de cluster
  # instavel neste projeto).
  docker-standalone = {
    vm_id = 2042
    ip    = "192.168.15.91/24"
    # Redimensionada em 17/12 pra caber o Infisical (PKI + cofre de
    # segredos, decisao de escopo de arquitetura do mesmo dia): app +
    # Redis nesta VM, Postgres reaproveitado do postgres-shared (mesmo
    # padrao do Keycloak/Forgejo) -- evita subir um Postgres dedicado so
    # pra isso. Bem abaixo do "pequeno" oficial da Infisical (pensado pra
    # empresa real), suficiente pro trafego de um laboratorio solo.
    cores        = 4
    memory       = 8192
    disk         = 30
    datastore_id  = "DATA"
    tags          = ["lab", "ops", "docker"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
}

template_vm_id = 9000
