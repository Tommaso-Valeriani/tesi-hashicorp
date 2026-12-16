output "ip_nodi" {
  value = { for nome, nodo in var.nodes : nome => nodo.ip }
}
