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
# existe em modules/vm-fleet/variables.tf. Achado real em 2026-12-01: essa
# variavel tinha uma copia manual do mesmo tipo, que ficou pra tras quando o
# modulo ganhou campos novos (memory_floating, depois extra_disks) -- o
# Terraform converte o valor do .tfvars pro tipo da RAIZ primeiro, e
# silenciosamente DESCARTA (sem erro) qualquer campo que a raiz nao conhece,
# antes mesmo de repassar pro modulo. O modulo e a unica fonte de verdade do
# formato; a raiz so repassa.
variable "vms" {
  type = any
}
