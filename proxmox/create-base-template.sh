#!/bin/bash
# Crea il template base (cloud image Ubuntu 24.04) sul nodo Proxmox.
# Da eseguire sul nodo come root. Uso: ./create-base-template.sh /percorso/chiave.pub

# Controllo il corretto svolgimento dello script
set -euo pipefail

# Variabili di configurazione
VMID=${VMID:-9000}
NAME=${NAME:-ubuntu-2404-base}
STORAGE=${STORAGE:-Raid1ZFS}
BRIDGE=${BRIDGE:-vmbr0}

#Immagine di Ubuntu
IMG_URL=https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
IMG=/tmp/noble-server-cloudimg-amd64.img

# Controllo che lo script venga lanciato con il parametro giusto
PUBKEY=${1:?Uso: $0 /percorso/chiave_pubblica.pub}

# Controllo che la VM da creare non esista gia'
if qm status "$VMID" >/dev/null 2>&1; then
  echo "La VM $VMID esiste gia', non faccio nulla."
  exit 0
fi

# Download dell'immagine
[ -f "$IMG" ] || wget -O "$IMG" "$IMG_URL"

# Creazione della VM in Proxmox
qm create "$VMID" --name "$NAME" --memory 2048 --cores 2 --cpu host --net0 virtio,bridge="$BRIDGE" --scsihw virtio-scsi-pci --ostype l26
# Importazione del disco di Ubuntu nello storage di Proxmox
qm set "$VMID" --scsi0 "$STORAGE":0,import-from="$IMG"
# Configurazione Cloud-Init (per configurare automaticamente una VM)
qm set "$VMID" --ide2 "$STORAGE":cloudinit --boot order=scsi0 --serial0 socket --vga serial0 --agent enabled=1
# Configurazione utente e SSH
qm set "$VMID" --ciuser ubuntu --sshkeys "$PUBKEY"
# Dimensionamento del disco
qm resize "$VMID" scsi0 20G
# Conversione in template
qm template "$VMID"
echo "Template $NAME ($VMID) creato."
