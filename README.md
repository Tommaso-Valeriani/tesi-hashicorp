# Tesi: ecosistema HashiCorp su Proxmox
Infrastruttura descritta interamente da codice: template di VM (Packer), macchine
virtuali (Terraform) e applicazioni a container (Nomad) su un nodo Proxmox VE.
 
## Struttura
- `proxmox/`     script da eseguire sul nodo (template di base)
- `packer/`      template finale con Docker, Nomad e Consul
- `terraform/`   VM, configurazione di Consul, Nomad e Vault, parametri del kernel
  - `templates/` modelli (`.tftpl`) dei file di configurazione
- `nomad/`       job (applicazioni, load balancer, autoscaler)
- `vault/`       integrazione tra Vault e Nomad
- `app/`         applicazione "lista della spesa" (PHP), Dockerfile e script SQL
- `misure/`      script per le prove di carico e risultati
- `docs/`        note
 
## Prerequisiti
- Proxmox VE (testato con 9.3.1), nodo `pve00`, storage `Raid1ZFS`, bridge `vmbr0`.
- Macchina Linux sulla stessa rete con Packer, Terraform e il CLI di Nomad, Git e una chiave SSH ed25519 (`~/.ssh/id_ed25519`).
- Piano IP (rete /24, gateway 192.168.60.1): server Nomad .30, client .31 e seguenti, VM temporanea di Packer .39.
- IP_NODO, presente al punto 2, indica l'indirizzo del nodo Proxmox.
- Chiave pubblica, presente al punto 2, e' intesa come la chiave pubblica della macchina Linux di lavoro.
- CLI di Nomad sulla macchina di lavoro (`sudo apt install nomad`), con il servizio disattivato (`sudo systemctl disable --now nomad`), viene utilizzato esclusivamente come client.
- Docker installato sulla macchina di lavoro e un account Docker Hub.
 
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
non dono state caricate le variabili.
 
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
1. clonazione del template 9010 in un server e tre client (usando la mappa `nodes`, con un `role` per macchina);
2. copia via SSH la configurazione di Consul (modelli in `terraform/templates/`) e riavvia il servizio;
3. copia la configurazione di Nomad, che dipende da quella di Consul, e riavvia il servizio;
4. installa e configura Vault sul server;
5. aumenta su ogni nodo la tabella `conntrack` (`conntrack.tf`).
 
I modelli `.tftpl` sono compilati in `main.tf` con `templatefile()`, usando nome, IP e IP del server di ciascuna macchina. Cambiare RAM o core nella mappa `nodes` riavvia le VM.
I file veri (*.tfvars) sono esclusi da Git, nel repository e' presente esclusivamente l'esempio.
Gli host volume (cartelle del client utilizzate per gestire i dati persistenti), vengono dichiarate tramite `host_volumes` all'interno della mappa `nodes`.
 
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
 
## 6. Applicazione completa con volumi, segreti e database
Il job `webapp` avvia MySQL e l'applicazione PHP. I dati vengono mantenuti in un host volume, le password in Vault, l'indirizzo del database deriva da Consul.
 
### 6.1 Inizializzare Vault (una sola volta)
Accesso al server tramite ssh:
```
ssh -t ubuntu@IP_SERVER
export VAULT_ADDR=http://127.0.0.1:8200
vault operator init -key-shares=1 -key-threshold=1
vault operator unseal
```
 
`init` mostra la chiave di sblocco e il root token: vanno conservati fuori dal repository.
Dopo ogni riavvio del server Vault torna sigillato e va ripetuto `vault operator unseal`.
 
### 6.2 Collegare Vault e Nomad
Dalla radice del repository, sulla macchina di lavoro:
```
scp vault/setup-nomad.sh ubuntu@IP_SERVER:
```
 
In seguito, sul server (il token si incolla al prompt):
```
export VAULT_ADDR=http://127.0.0.1:8200
read -rs VAULT_TOKEN
export VAULT_TOKEN
bash setup-nomad.sh
```
 
### 6.3 Creare i segreti dell'applicazione
Sempre sul server, con password casuali:
```
vault kv put secret/default/webapp/db password="$(openssl rand -hex 16)" root_password="$(openssl rand -hex 16)"
```
 
MySQL usa queste password solo al primo avvio con il volume vuoto: rigenerarle dopo non aggiorna il database.
 
### 6.4 Costruire e pubblicare l'immagine
```
docker login
IMAGE=UTENTE/lista-spesa TAG=1.0 ./app/build.sh
```
 
### 6.5 Avviare il job
Dalla radice del repository, il job legge gli script SQL da `app/sql/`:
```
nomad job run -var="immagine=UTENTE/lista-spesa:1.0" nomad/webapp.nomad.hcl
nomad job status webapp
nomad alloc status ID-ALLOCAZIONE
```
 
L'applicazione non si raggiunge tramite la porta della replica, ma dal load balancer (punto 7): `http://IP_CLIENT/login.php`, le repliche web usano porte assegnate da Nomad.
 
Credenziali di accesso al servizio (generate in automatico tramite lo script `02-popola.sql`):
- Email: `test@example.com`
- Password: `Password123!`
 
Per verificare la persistenza: inserisci un elemento nella lista, esegui `nomad job stop webapp`, rilancia il job e rileggi la lista.
 
## 7. Load balancer
```
nomad job run nomad/load-balancer.nomad.hcl
```
Un Nginx su ogni client, porta 80, che distribuisce le richieste tra le repliche di `webapp` lette da Consul.
L'applicazione risponde su `http://IP_CLIENT/login.php`. L'intestazione `X-Backend` indica la replica che ha risposto (ispeziona pagina > network > aggiorna pagina > login.php).
Le sessioni PHP sono salvate nel database (`app/sessions.php`), quindi il login vale su tutte le repliche.
 
Se il volume del database esisteva prima dell'aggiunta di `03-sessioni.sql`, la tabella va creata a mano:
```
nomad alloc exec -i -t=false -task mysql ID_DB sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" lista_spesa' < app/sql/03-sessioni.sql
```
 
## 8. Autoscaling dell'applicazione
```
nomad job run nomad/autoscaler.nomad.hcl
nomad scaling policy list
```
Il Nomad Autoscaler usa il plugin APM `nomad-apm` (senza Prometheus). La politica è nel gruppo `web` di `webapp.nomad.hcl`:
da 2 a 6 repliche con obiettivo del 70% della CPU assegnata e `cooldown` di un minuto.
Richiede il blocco `telemetry` nella configurazione dei client (già presente nel modello).
Le repliche web sono escluse da `nomad-client-1`, che ospita il database.
 
## 9. Prove di carico
Servono `ab` (`sudo apt install apache2-utils`), Python 3 e `NOMAD_ADDR` (~/.proxmox-env).
```
python3 misure/carico.py -c 30 -r 3 --url http://IP_CLIENT/login.php --nodo ubuntu@IP_CLIENT
```
Ogni prova crea una cartella in `misure/risultati/` con riepilogo, andamento nel tempo (CSV), output di `ab` ed errori di Nginx.
Per il confronto a repliche fisse: `nomad job stop autoscaler`, con `web` a sole 2 repliche.
Prima di una serie con autoscaling controllare che il job `autoscaler` sia `running`.
Terminata una serie senza autoscaling, ricordarsi di riavviarlo: `nomad job run nomad/autoscaler.nomad.hcl`.
 
## Limiti attuali, possibili sviluppi futuri
- Vault è senza TLS, con una sola chiave di sblocco e sblocco manuale.
- Il database è legato al client che ospita il volume.
- Il load balancer è raggiungibile con l'IP di un singolo client: manca un IP virtuale.
- L'autoscaler considera solo la CPU delle repliche, non quella libera sulle VM né il database.
 
## Problemi noti
- Il plugin `proxmox-clone` di Packer reimposta controller disco, CPU e tipo di OS ai suoi
  valori predefiniti: vanno dichiarati nel file, altrimenti la VM non parte.
- Lo storage Proxmox serializza i cloni: Terraform va lanciato con `-parallelism=1`.
- Il servizio Consul del server rischia di restare in `activating` e di venire riavviato da systemd ogni 90 secondi, anche se Consul funziona: senza `retry_join` il server non segnala a systemd
  di essere pronto. Nel modello del server va specificato `retry_join` verso se stesso.
- Un file generato da un blocco `template` di Nomad e montato nel container come
  file singolo non si aggiorna: Nomad lo sostituisce con un file nuovo e Docker continua a vedere quello vecchio.
  In `frontend.nomad.hcl`, all'interno della sezione `config`, va montata la cartella (`local:/etc/nginx/conf.d`).
- Senza il blocco `telemetry` l'autoscaler legge CPU pari a zero.
- Con molte connessioni la tabella `conntrack` (65536 voci) si riempie, portando a controlli di salute falliti ed errori.
- `range service "mysql"` elenca solo le istanze sane: un controllo fallito svuota il file e riavvia le repliche, risolvibile usando `mysql|any`.
- MySQL accetta di base 151 connessioni e sotto carico ne riceve troppe (`Too many connections`), impostato a `--max-connections=500`.
 