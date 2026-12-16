variable "proxmox_endpoint" {
  type    = string
  default = "https://192.168.60.21:8006/"
}

variable "proxmox_node" {
  type    = string
  default = "pve00"
}

variable "template_vm_id" {
  type    = number
  default = 9010
}

variable "gateway" {
  type    = string
  default = "192.168.60.1"
}

variable "ssh_public_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "nodes" {
  type = map(object({
    vm_id  = number
    ip     = string
    cores  = number
    memory = number
    role   = string
  }))
  default = {
    "nomad-server-1" = { vm_id = 200, ip = "192.168.60.30", cores = 1, memory = 1024, role = "server" }
    "nomad-client-1" = { vm_id = 201, ip = "192.168.60.31", cores = 2, memory = 2048, role = "client" }
    "nomad-client-2" = { vm_id = 202, ip = "192.168.60.32", cores = 2, memory = 2048, role = "client" }
  }
}

variable "ssh_private_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519"
}
