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
  description = "Path to the SSH public key injected into cloned VMs via cloud-init"
}

variable "vm_user" {
  type    = string
  default = "ubuntu"
}

# "any" de proposito -- NAO duplicar aqui o schema do map(object(...)) que ja
# existe em modules/vm-fleet/variables.tf (mesma licao aprendida no
# platform-ci em 2026-12-01: copia manual do schema fica pra tras quando o
# modulo ganha campos novos, e o Terraform descarta silenciosamente os
# campos que a raiz nao conhece). O modulo e a unica fonte de verdade.
variable "vms" {
  type = any
}
