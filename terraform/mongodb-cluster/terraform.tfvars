gateway             = "192.168.15.1"
ssh_public_key_path = "~/.ssh/homelab_ed25519.pub"

# vm_id 2039/2040/2041, IP .88/.89/.90: proximos livres acima do k8s-tools
# (2036-2038/.85-.87). Backend do Gravitee APIM (Management API + Gateway
# exigem Mongo, nao reaproveitam o Postgres HA) -- decisao de 2026-12-16 de
# NAO colocar isso dentro de nenhum cluster k8s (nem via operator, nem
# standalone): e so metadado de configuracao de um API Gateway, nao dado de
# producao critico, e um operator clusterizado seria desproporcional pra
# essa carga -- mesmo padrao standalone ja usado pro Postgres HA/Wazuh/
# Semaphore. Topologia: 3 VMs pares, replica set do MongoDB (nao Patroni --
# o proprio driver do MongoDB ja e "replica-set aware", descobre o
# primario sozinho via connection string com os 3 hosts; nao precisa de
# HAProxy na frente como o Postgres precisou).
#
# Percona Server for MongoDB (nao mongodb-org da MongoDB Inc.) -- desde a
# v4.0+ o pacote oficial e SSPL (nao e open source de verdade pelos
# criterios OSI), o Percona e fork 100% compativel, licenca AGPLv3 real,
# com backup/auditoria/encryption-at-rest de graca (recursos que na
# MongoDB Inc. so existem na versao paga). Mesma logica ja usada pra
# preferir Forgejo/Gravitee (Apache 2.0) em vez de alternativas fechadas.
#
# Disco de dados dedicado (extra_disks) formatado XFS -- recomendacao
# oficial da propria MongoDB pro mecanismo de armazenamento WiredTiger
# (melhor throughput de I/O que ext4), separado do disco de SO de proposito
# (mesmo principio ja usado no disco dedicado do Longhorn).
#
# RAM enxuta (3GB, 2 vCPU) -- e so metadado de configuracao do Gateway
# (definicoes de API, planos, usuarios), carga muito mais leve que o
# Postgres HA (que guarda dado real do Forgejo/Keycloak).
vms = {
  mongodb-gravitee-1 = {
    vm_id         = 2039
    ip            = "192.168.15.88/24"
    cores         = 2
    memory        = 3072
    disk          = 20
    datastore_id  = "DATA"
    tags          = ["lab", "data"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    extra_disks = [
      { size = 20 }
    ]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
  mongodb-gravitee-2 = {
    vm_id         = 2040
    ip            = "192.168.15.89/24"
    cores         = 2
    memory        = 3072
    disk          = 20
    datastore_id  = "DATA"
    tags          = ["lab", "data"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    extra_disks = [
      { size = 20 }
    ]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
  mongodb-gravitee-3 = {
    vm_id         = 2041
    ip            = "192.168.15.90/24"
    cores         = 2
    memory        = 3072
    disk          = 20
    datastore_id  = "DATA"
    tags          = ["lab", "data"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    extra_disks = [
      { size = 20 }
    ]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
}

template_vm_id = 9000
