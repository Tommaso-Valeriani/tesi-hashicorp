#!/bin/bash
set -euo pipefail
apt-get autoremove -y
apt-get clean
cloud-init clean --logs
truncate -s 0 /etc/machine-id
