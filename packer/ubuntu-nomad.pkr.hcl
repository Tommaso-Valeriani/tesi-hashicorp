packer {
  required_plugins {
    proxmox = {
      version = ">= 1.2.0"
      source  = "github.com/hashicorp/proxmox"
    }
  }
}

source "proxmox-clone" "nomad_node" {
  proxmox_url              = var.proxmox_url
  username                 = var.proxmox_username
  token                    = var.proxmox_token
  insecure_skip_tls_verify = var.proxmox_insecure_tls

  node                 = var.proxmox_node
  clone_vm             = var.base_template_name
  full_clone           = true
  vm_id                = var.template_vm_id
  vm_name              = var.template_name
  template_description = "Ubuntu 24.04 con Docker, Nomad e Consul"

  cores           = var.cores
  memory          = var.memory
  cpu_type        = "host"
  os              = "l26"
  scsi_controller = "virtio-scsi-pci"
  qemu_agent      = false

  network_adapters {
    model  = "virtio"
    bridge = var.network_bridge
  }

  ipconfig {
    ip      = "${var.build_ip}/${var.network_prefix}"
    gateway = var.gateway
  }

  ssh_host             = var.build_ip
  ssh_username         = var.ssh_username
  ssh_private_key_file = var.ssh_private_key_file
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
