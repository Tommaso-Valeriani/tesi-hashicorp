#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

cloud-init status --wait || true

apt-get update
apt-get upgrade -y
apt-get install -y qemu-guest-agent ca-certificates curl gnupg unzip lsb-release
systemctl enable qemu-guest-agent

# Docker (repository ufficiale)
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io

# Nomad e Consul (repository HashiCorp)
curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo $VERSION_CODENAME) main" > /etc/apt/sources.list.d/hashicorp.list
apt-get update
apt-get install -y nomad consul

# La configurazione e l'avvio dei servizi arrivano dopo, per ogni nodo
systemctl disable nomad consul || true
