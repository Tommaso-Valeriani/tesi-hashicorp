packer {
  required_plugins {
    proxmox = {
      version = ">= 1.2.0"
      source  = "github.com/hashicorp/proxmox"
    }
  }
}

variable "proxmox_url" {
  type    = string
  default = "https://192.168.60.21:8006/api2/json"
}

variable "proxmox_username" {
  type    = string
  default = "terraform@pve!token"
}

variable "proxmox_token" {
  type      = string
  sensitive = true
}

source "proxmox-clone" "nomad_node" {
  proxmox_url              = var.proxmox_url
  username                 = var.proxmox_username
  token                    = var.proxmox_token
  insecure_skip_tls_verify = true

  node       = "pve00"
  clone_vm   = "ubuntu-2404-base"
  full_clone = true
  vm_id      = 9010
  vm_name    = "tpl-nomad-node"
  template_description = "Ubuntu 24.04 con Docker, Nomad e Consul"

  cores           = 2
  memory          = 2048
  cpu_type        = "host"
  os              = "l26"
  scsi_controller = "virtio-scsi-pci"
  qemu_agent      = false

  network_adapters {
    model  = "virtio"
    bridge = "vmbr0"
  }

  ipconfig {
    ip      = "192.168.60.39/24"
    gateway = "192.168.60.1"
  }

  ssh_host             = "192.168.60.39"
  ssh_username         = "ubuntu"
  ssh_private_key_file = "~/.ssh/id_ed25519"
  ssh_timeout          = "10m"
}

build {
  sources = ["source.proxmox-clone.nomad_node"]

  provisioner "shell" {
    execute_command = "sudo -E bash '{{ .Path }}'"
    scripts = [
      "scripts/install.sh",
      "scripts/cleanup.sh"
    ]
  }
}
