# Tesi: ecosistema HashiCorp su Proxmox
Infrastruttura descritta interamente da codice: template di VM (Packer), macchine
virtuali (Terraform) e applicazioni a container (Nomad) su un nodo Proxmox VE.

## Struttura
- `proxmox/`   script da eseguire sul nodo (template di base)
- `packer/`    template finale con Docker, Nomad e Consul
- `terraform/` VM e configurazione di Nomad
- `nomad/`     job (applicazioni)
- `docs/`      note

## Prerequisiti
- Proxmox VE (testato con 9.3.1), nodo `pve00`, storage `Raid1ZFS`, bridge `vmbr0`.
- Macchina Linux sulla stessa rete con Packer, Terraform e il CLI di Nomad, Git e una chiave SSH ed25519 (`~/.ssh/id_ed25519`).
- Piano IP (rete /24, gateway 192.168.60.1): server Nomad .30, client .31 e seguenti, VM temporanea di Packer .39.
- IP_NODO, presente al punto 2, indica l'indirizzo del nodo Proxmox.
- La chiave pubblica, presente al punto 2, e' intesa come la chiave pubblica della macchina Linux di lavoro.

## 0. Accessi a Proxmox (manuale una volta sola)
1. Utente `terraform@pve`.
2. Permessi sul path `/` con Propagate: `PVEVMAdmin`, `PVEDatastoreUser`, `PVESDNUser`.
3. API token `token` per quell'utente, **senza** Privilege Separation.

## 1. Variabili d'ambiente
File `~/.proxmox-env` (fuori dal repository, `chmod 600`), poi `source ~/.proxmox-env`:
```
export PROXMOX_VE_API_TOKEN='terraform@pve!token=SEGRETO'
export PKR_VAR_proxmox_token='SEGRETO'
export TF_CLI_ARGS_apply='-parallelism=1'
export NOMAD_ADDR='http://192.168.60.30:4646'
```
(Parallelism=1 evita che, al lancio di terraform, una o piu' VM non vengano create causa concorrenza)

## 2. Template di base (ID 9000)
Copia la chiave pubblica sul nodo e lancia lo script:
```
scp ~/.ssh/id_ed25519.pub root@IP_NODO:/tmp/chiave-ssh.pub
scp proxmox/create-base-template.sh root@IP_NODO:/root/
ssh root@IP_NODO 'bash /root/create-base-template.sh /tmp/chiave-ssh.pub'
```

## 3. Template finale con Packer (ID 9010)
```
cd packer
packer init .
packer validate .
packer build .
```

## 4. VM con Terraform
```
cd terraform
terraform init
terraform plan
terraform apply
```
Crea un server e due client Nomad e ne scrive la configurazione.
Verifica: `nomad server members` e `nomad node status`.

## 5. Primo job
```
cd nomad
nomad job run web.nomad.hcl
nomad job status web
```

## Problemi noti
- Il plugin `proxmox-clone` di Packer reimposta controller disco, CPU e tipo di OS ai suoi
  valori predefiniti: vanno dichiarati nel file, altrimenti la VM non parte.
- Lo storage Proxmox serializza i cloni: Terraform va lanciato con `-parallelism=1`.
