variable "proxmox_url" {
  type        = string
  description = "URL dell'API di Proxmox, es. https://IP:8006/api2/json"
}

variable "proxmox_username" {
  type        = string
  description = "Utente e token, es. terraform@pve!token"
}

variable "proxmox_token" {
  type        = string
  sensitive   = true
  description = "Segreto del token (si passa con PKR_VAR_proxmox_token)"
}

variable "proxmox_insecure_tls" {
  type        = bool
  default     = false
  description = "true se il certificato di Proxmox e' autofirmato"
}

variable "proxmox_node" {
  type        = string
  description = "Nome del nodo Proxmox, es. pve"
}

variable "base_template_name" {
  type        = string
  default     = "ubuntu-2404-base"
  description = "Nome del template di base da clonare"
}

variable "template_vm_id" {
  type        = number
  default     = 9010
  description = "ID del template che Packer produce"
}

variable "template_name" {
  type    = string
  default = "tpl-nomad-node"
}

variable "network_bridge" {
  type    = string
  default = "vmbr0"
}

variable "build_ip" {
  type        = string
  description = "IP statico, libero, della VM temporanea di build"
}

variable "network_prefix" {
  type    = number
  default = 24
}

variable "gateway" {
  type        = string
  description = "Gateway della rete"
}

variable "ssh_username" {
  type    = string
  default = "ubuntu"
}

variable "ssh_private_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519"
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory" {
  type    = number
  default = 2048
}
