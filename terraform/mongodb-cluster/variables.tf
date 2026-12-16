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
  description = "Network gateway for the cloned VMs, e.g. 192.168.15.1"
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

# type = any (nao um object() estrito) -- decisao ja tomada no platform-ci
# depois de um bug real de schema duplicado (campo novo descartado em
# silencio pelo schema da raiz antes de chegar no modulo). O modulo
# vm-fleet e a unica fonte de verdade do formato, incluindo o suporte a
# extra_disks (usado aqui pro volume de dados XFS dedicado, separado do
# disco de SO).
variable "vms" {
  type = any
}
