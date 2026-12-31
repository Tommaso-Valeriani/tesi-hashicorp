# Tabella conntrack più capiente sui nodi: con il valore predefinito (65536)
# si riempie sotto carico e il kernel scarta i pacchetti, falsando i risultati dei test.

locals {
  conntrack_conf = <<-EOT
    net.netfilter.nf_conntrack_max = 524288
    net.netfilter.nf_conntrack_tcp_timeout_time_wait = 30
  EOT
}

resource "terraform_data" "conntrack" {
  for_each   = var.nodes
  depends_on = [terraform_data.nomad_config]

  triggers_replace = [
    proxmox_virtual_environment_vm.nomad_node[each.key].id,
    local.conntrack_conf,
  ]

  connection {
    type        = "ssh"
    host        = each.value.ip
    user        = var.vm_username
    private_key = file(pathexpand(var.ssh_private_key_file))
  }

  provisioner "file" {
    content     = local.conntrack_conf
    destination = "/tmp/90-conntrack.conf"
  }

  provisioner "remote-exec" {
    inline = [
      # Il modulo va caricato all'avvio, prima che vengano applicati i sysctl.
      "echo nf_conntrack | sudo tee /etc/modules-load.d/conntrack.conf",
      "sudo modprobe nf_conntrack",
      "sudo mv /tmp/90-conntrack.conf /etc/sysctl.d/90-conntrack.conf",
      "sudo chown root:root /etc/sysctl.d/90-conntrack.conf",
      "sudo sysctl --system",
    ]
  }
}
