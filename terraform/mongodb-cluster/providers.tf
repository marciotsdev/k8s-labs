terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.66.0"
    }
  }
}

# Credenciais via PROXMOX_VE_ENDPOINT / PROXMOX_VE_API_TOKEN / PROXMOX_VE_INSECURE
# (mesmo padrao do restante do k8s-labs) -- nunca armazenadas neste repo.
#
# Bloco ssh -- pre-requisito pra upload de snippet de cloud-init (recurso
# proxmox_virtual_environment_file, content_type=snippets), usado pelo
# modulo vm-fleet quando cloudinit_install_agent=true -- a API do Proxmox
# nao aceita upload de snippet, o provider faz via SSH direto no node.
# Reaproveita o ssh-agent ja carregado na maquina (mesmo acesso root@pve
# que ja existe pra outras tarefas do lab) -- nenhum segredo novo aqui.
provider "proxmox" {
  ssh {
    agent    = true
    username = "root"
  }
}
