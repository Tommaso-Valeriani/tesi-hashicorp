# Tesi: ecosistema HashiCorp su Proxmox
Infrastruttura descritta interamente da codice: template di VM (Packer), macchine
virtuali (Terraform) e applicazioni a container (Nomad) su un nodo Proxmox VE.

## Struttura
- `proxmox/`     script da eseguire sul nodo (template di base)
- `packer/`      template finale con Docker, Nomad e Consul
- `terraform/`   VM e configurazione di Nomad
  - `templates/` modelli (`.tftpl`) dei file di configurazione di Consul e Nomad
- `nomad/`       job (applicazioni)
- `docs/`        note

## Prerequisiti
- Proxmox VE (testato con 9.3.1), nodo `pve00`, storage `Raid1ZFS`, bridge `vmbr0`.
- Macchina Linux sulla stessa rete con Packer, Terraform e il CLI di Nomad, Git e una chiave SSH ed25519 (`~/.ssh/id_ed25519`).
- Piano IP (rete /24, gateway 192.168.60.1): server Nomad .30, client .31 e seguenti, VM temporanea di Packer .39.
- IP_NODO, presente al punto 2, indica l'indirizzo del nodo Proxmox.
- Chiave pubblica, presente al punto 2, e' intesa come la chiave pubblica della macchina Linux di lavoro.
- CLI di Nomad sulla macchina di lavoro (`sudo apt install nomad`), con il servizio disattivato (`sudo systemctl disable --now nomad`), viene utilizzato esclusivamente come client.

Gli indirizzi del piano IP sono quelli presenti nell'ambiente di test, vanno adattati al proprio ambiente.
I file di uso effettivi (`*.auto.pkrvars.hcl`, `*.tfvars`, `.proxmox-env`) sono esclusi da Git, fare riferimento agli esempi forniti per dimensionare le metriche al proprio ambiente.

## Accessi a Proxmox
1. Utente `terraform@pve`.
2. Permessi sul path `/` con Propagate: `PVEVMAdmin`, `PVEDatastoreUser`, `PVESDNUser`.
3. API token `token` per quell'utente, **senza** Privilege Separation.

## 1. Variabili d'ambiente
I segreti e l'indirizzo di Nomad vivono in un file **esterno** dal repository.
Il file puo' essere creato a partire dall'esempio:
```
cp proxmox-env.example ~/.proxmox-env
nano ~/.proxmox-env
chmod 600 ~/.proxmox-env
```

Prima di lanciare Packer, Terraform o Nomad, in **ogni** terminale nuovo, carica le variabili:
```
source ~/.proxmox-env
```

Tramite source le variabili restano nel terminale corrente, se un comando lamenta di un token mancante o vuoto, spesso
ci si e' dimenticati questo passo.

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
cp packer.auto.pkrvars.hcl.example packer.auto.pkrvars.hcl
nano packer.auto.pkrvars.hcl	# adatta i valori al tuo ambiente
packer init .
packer validate .
packer build .
```

## 4. VM, Consul e Nomad con Terraform
```
cd terraform
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars	# adatta i valori al tuo ambiente 
terraform init
terraform plan
terraform apply
```

Terraform esegue, nell'ordine:
1. clonazione del template 9010 in un server e due client (usando la mappa `nodes`, con un `role` per macchina);
2. copia via SSH la configurazione di Consul (modelli in `terraform/templates/`) e riavvia il servizio;
3. copia la configurazione di Nomad, che dipende da quella di Consul, e riavvia il servizio.

I modelli `.tftpl` sono compilati con `templatefile()` usando nome, IP e IP del server di ciascuna macchina. Cambiare RAM o core nella mappa `nodes` riavvia le VM.
I file veri (*.tfvars) sono esclusi da Git, nel repository e' presente esclusivamente l'esempio.

Verifica:
```
ssh ubuntu@IP_SERVER 'consul members'
ssh ubuntu@IP_SERVER 'consul catalog services'
nomad server members
nomad node status
```

Interfacce web:
- Nomad su `http://IP_SERVER:4646`.
- Consul su `http://IP_SERVER:8500`.

## 5. Job
Con `NOMAD_ADDR` impostato, per il collegamento al server Nomad (vedi punto 1):
```
cd nomad
nomad job run web.nomad.hcl          # nginx in due repliche (primo esperimento)
nomad job run api.nomad.hcl          # servizio api, 2 istanze, registrato in Consul
nomad job run frontend.nomad.hcl     # nginx che trova api tramite Consul
nomad job status
```

`frontend` genera la propria configurazione con un blocco `template`, che ottiene da Consul gli indirizzi di `api`.

Verifica:
```
nomad job scale api 3
for i in 1 2 3 4 5 6; do curl -s http://IP_CLIENT:8080; echo; done
```

Le risposte si alternano tra le istanze di `api`, e aumentano quando le istanze crescono. Attenzione: `nomad job scale` cambia lo stato del cluster ma non il file,
rilanciando `nomad job run api.nomad.hcl` si torna al `count` scritto nel file.

## Problemi noti
- Il plugin `proxmox-clone` di Packer reimposta controller disco, CPU e tipo di OS ai suoi
  valori predefiniti: vanno dichiarati nel file, altrimenti la VM non parte.
- Lo storage Proxmox serializza i cloni: Terraform va lanciato con `-parallelism=1`.
- Il servizio Consul del server rischia di restare in `activating` e di venire riavviato da systemd ogni 90 secondi, anche se Consul funziona: senza `retry_join` il server non segnala a systemd
  di essere pronto. Nel modello del server va specificato `retry_join` verso se stesso.
- Un file generato da un blocco `template` di Nomad e montato nel container come
  file singolo non si aggiorna: Nomad lo sostituisce con un file nuovo e Docker continua a vedere quello vecchio.
  In `frontend.nomad.hcl`, all'interno della sezione `config`, va montata la cartella (`local:/etc/nginx/conf.d`).
