terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.66.0"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = true
}

resource "proxmox_virtual_environment_vm" "nomad_node" {
  for_each  = var.nodes
  name      = each.key
  node_name = var.proxmox_node
  vm_id     = each.value.vm_id

  clone {
    vm_id = var.template_vm_id
  }

  agent {
    enabled = true
    timeout = "5m"
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  initialization {
    datastore_id = "Raid1ZFS"
    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }
    user_account {
      username = "ubuntu"
      keys     = [trimspace(file(pathexpand(var.ssh_public_key_file)))]
    }
  }
}

locals {
  server_ip = one([for n in var.nodes : n.ip if n.role == "server"])

  nomad_conf = {
    for name, n in var.nodes : name => templatefile(
      "${path.module}/templates/nomad-${n.role}.hcl.tftpl",
      { name = name, ip = n.ip, server_ip = local.server_ip }
    )
  }
}

resource "terraform_data" "nomad_config" {
  for_each = var.nodes

  triggers_replace = [
    proxmox_virtual_environment_vm.nomad_node[each.key].id,
    local.nomad_conf[each.key],
  ]

  connection {
    type        = "ssh"
    host        = each.value.ip
    user        = "ubuntu"
    private_key = file(pathexpand(var.ssh_private_key_file))
  }

  provisioner "file" {
    content     = local.nomad_conf[each.key]
    destination = "/tmp/nomad.hcl"
  }

  provisioner "remote-exec" {
    inline = [
      "sudo mv /tmp/nomad.hcl /etc/nomad.d/nomad.hcl",
      "sudo chown root:root /etc/nomad.d/nomad.hcl",
      "sudo systemctl enable nomad",
      "sudo systemctl restart nomad",
    ]
  }
}
