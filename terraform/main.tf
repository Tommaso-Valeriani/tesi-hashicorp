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
  insecure = var.insecure_tls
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
    bridge = var.network_bridge
    model  = "virtio"
  }

  initialization {
    datastore_id = var.datastore_id
    ip_config {
      ipv4 {
        address = "${each.value.ip}/${var.network_prefix}"
        gateway = var.gateway
      }
    }
    user_account {
      username = var.vm_username
      keys     = [trimspace(file(pathexpand(var.ssh_public_key_file)))]
    }
  }
}

locals {
  server_ip = one([for n in var.nodes : n.ip if n.role == "server"])

  nomad_conf = {
    for name, n in var.nodes : name => templatefile(
      "${path.module}/templates/nomad-${n.role}.hcl.tftpl",
      { name = name, ip = n.ip, server_ip = local.server_ip, host_volumes = n.host_volumes }
    )
  }

  consul_conf = {
    for name, n in var.nodes : name => templatefile(
      "${path.module}/templates/consul-${n.role}.hcl.tftpl",
      { name = name, ip = n.ip, server_ip = local.server_ip }
    )
  }
}

resource "terraform_data" "nomad_config" {
  for_each = var.nodes
  depends_on = [terraform_data.consul_config]

  triggers_replace = [
    proxmox_virtual_environment_vm.nomad_node[each.key].id,
    local.nomad_conf[each.key],
  ]

  connection {
    type        = "ssh"
    host        = each.value.ip
    user        = var.vm_username
    private_key = file(pathexpand(var.ssh_private_key_file))
  }

  provisioner "file" {
    content     = local.nomad_conf[each.key]
    destination = "/tmp/nomad.hcl"
  }

  provisioner "remote-exec" {
    inline = concat(
      [for v in each.value.host_volumes : "sudo mkdir -p /opt/nomad/volumes/${v}"],
      [
        "sudo mv /tmp/nomad.hcl /etc/nomad.d/nomad.hcl",
        "sudo chown root:root /etc/nomad.d/nomad.hcl",
        "sudo systemctl enable nomad",
        "sudo systemctl restart nomad",
      ]
    )
  }
}

resource "terraform_data" "consul_config" {
  for_each = var.nodes

  triggers_replace = [
    proxmox_virtual_environment_vm.nomad_node[each.key].id,
    local.consul_conf[each.key],
  ]

  connection {
    type        = "ssh"
    host        = each.value.ip
    user        = var.vm_username
    private_key = file(pathexpand(var.ssh_private_key_file))
  }

  provisioner "file" {
    content     = local.consul_conf[each.key]
    destination = "/tmp/consul.hcl"
  }

  provisioner "remote-exec" {
    inline = [
      "sudo mv /tmp/consul.hcl /etc/consul.d/consul.hcl",
      "sudo chown consul:consul /etc/consul.d/consul.hcl",
      "sudo chmod 640 /etc/consul.d/consul.hcl",
      "sudo systemctl enable consul",
      "sudo systemctl restart consul",
    ]
  }
}
