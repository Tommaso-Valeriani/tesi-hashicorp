locals {
  vault_conf = {
    for name, n in var.nodes : name => templatefile(
      "${path.module}/templates/vault.hcl.tftpl",
      { name = name, ip = n.ip }
    ) if n.role == "server"
  }
}

resource "terraform_data" "vault_config" {
  for_each = local.vault_conf

  triggers_replace = [
    proxmox_virtual_environment_vm.nomad_node[each.key].id,
    each.value,
  ]

  connection {
    type        = "ssh"
    host        = var.nodes[each.key].ip
    user        = var.vm_username
    private_key = file(pathexpand(var.ssh_private_key_file))
  }

  provisioner "file" {
    content     = each.value
    destination = "/tmp/vault.hcl"
  }

  provisioner "remote-exec" {
    inline = [
      "command -v vault || (sudo apt-get update && sudo apt-get install -y vault)",
      "sudo mkdir -p /opt/vault/data",
      "sudo chown -R vault:vault /opt/vault",
      "sudo mv /tmp/vault.hcl /etc/vault.d/vault.hcl",
      "sudo chown vault:vault /etc/vault.d/vault.hcl",
      "sudo chmod 640 /etc/vault.d/vault.hcl",
      "sudo systemctl enable vault",
      "sudo systemctl restart vault",
    ]
  }
}
