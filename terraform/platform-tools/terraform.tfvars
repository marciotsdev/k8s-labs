gateway             = "192.168.15.1"
ssh_public_key_path = "~/.ssh/homelab_ed25519.pub"

# Cluster novo (2026-12-10): plataforma de ferramentas compartilhadas
# (observability -- Prometheus/Grafana/Kiali -- e SSO via Keycloak), fora do
# k8s-ci (CI/build) e do k8s-backstage (app). vm_id 2036-2038, IP .85-.87:
# proximos livres acima do k8s-backstage-w3 (2029/.78) e do wazuh (2031/.80).
# Rede plana (mesma LAN de todo o lab) -- servicos expostos via
# LoadBalancer/ServiceLB, sem necessidade de ClusterMesh pra serem
# alcancaveis pelos outros clusters (mesmo padrao ja usado em todo o
# projeto: Forgejo, Argo CD, Tekton EventListener).
vms = {
  k8s-tools-cp = {
    vm_id         = 2036
    ip            = "192.168.15.85/24"
    cores         = 6
    memory        = 12288
    disk          = 50
    datastore_id  = "DATA"
    tags          = ["lab", "k8s", "env-platform-tools"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
  k8s-tools-w1 = {
    vm_id         = 2037
    ip            = "192.168.15.86/24"
    cores         = 6
    memory        = 12288
    disk          = 50
    datastore_id  = "DATA"
    tags          = ["lab", "k8s", "env-platform-tools"]
    agent_enabled = true
    dns_servers   = ["192.168.15.65", "192.168.15.1"]
    ssh_keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBO3BiGOxRN29Jfas+UGS0hV+JGKZedAl+IMpzwrzLs8 homelab-terraform-ansible",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBogEzcV72H1vVmvC849JTMTFYguxVw5QKl4JX85fRj0 thundercat@windows-claude",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJbotLXtaqwLd2a8vYRCOO3YbpMgIuMevYKhz9NoHJ4 root@pve",
    ]
  }
  k8s-tools-w2 = {
    vm_id         = 2038
    ip            = "192.168.15.87/24"
    cores         = 6
    memory        = 12288
    disk          = 50
    datastore_id  = "DATA"
    tags          = ["lab", "k8s", "env-platform-tools"]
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
