variable "proxmox_endpoint" {
  type        = string
  description = "URL dell'API di Proxmox, es. https://IP:8006/"
}

variable "proxmox_node" {
  type        = string
  description = "Nome del nodo Proxmox, es. pve"
}

variable "insecure_tls" {
  type        = bool
  default     = false
  description = "true se il certificato di Proxmox e' autofirmato"
}

variable "template_vm_id" {
  type        = number
  default     = 9010
  description = "ID del template creato con Packer"
}

variable "network_bridge" {
  type    = string
  default = "vmbr0"
}

variable "datastore_id" {
  type        = string
  description = "Storage dove stanno i dischi delle VM e il disco cloud-init"
}

variable "gateway" {
  type        = string
  description = "Gateway della rete"
}

variable "network_prefix" {
  type    = number
  default = 24
}

variable "vm_username" {
  type    = string
  default = "ubuntu"
}

variable "ssh_public_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "ssh_private_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519"
}

variable "nodes" {
  type = map(object({
    vm_id  = number
    ip     = string
    cores  = number
    memory = number
    role   = string
    host_volumes = optional(list(string), [])
  }))
  description = "Macchine da creare: nome => caratteristiche (role: server o client)"
}
