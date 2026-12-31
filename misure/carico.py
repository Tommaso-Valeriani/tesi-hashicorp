#!/usr/bin/env python3
"""Prova di carico ripetibile per l'autoscaling di webapp.

Uso:  python3 misure/carico.py -c 30 -r 3 [-k]
Serve NOMAD_ADDR nell'ambiente (source ~/.proxmox-env) e il comando ab.
"""
import argparse, collections, csv, json, os, re, subprocess, sys, time, urllib.request
from datetime import datetime, timezone

p = argparse.ArgumentParser()
p.add_argument("-c", "--concorrenza", type=int, default=30)
p.add_argument("-t", "--durata", type=int, default=180, help="secondi di carico")
p.add_argument("-r", "--ripetizioni", type=int, default=1)
p.add_argument("-k", "--keepalive", action="store_true")
p.add_argument("--url", default="http://192.168.60.31/login.php")
p.add_argument("--nodo", default="ubuntu@192.168.60.31", help="per leggere conntrack")
p.add_argument("--minimo", type=int, default=2, help="repliche di partenza")
args = p.parse_args()

NOMAD = os.environ.get("NOMAD_ADDR") or sys.exit("NOMAD_ADDR mancante: source ~/.proxmox-env")
INTERVALLO = 5


def api(percorso):
    with urllib.request.urlopen(NOMAD + percorso, timeout=10) as r:
        return json.load(r)


def repliche():
    g = api("/v1/job/webapp/scale")["TaskGroups"]["web"]
    return g["Desired"], g["Running"]


def cpu_web():
    """MHz usati da ogni replica web in esecuzione."""
    valori = []
    for a in api("/v1/job/webapp/allocations"):
        if a["TaskGroup"] == "web" and a["ClientStatus"] == "running":
            try:
                s = api(f"/v1/client/allocation/{a['ID']}/stats")
                valori.append(s["ResourceUsage"]["CpuStats"]["TotalTicks"])
            except Exception:
                pass  # replica appena creata o in chiusura
    return valori


def cpu_db():
    """MHz usati dal database."""
    try:
        return round(sum(api(f"/v1/client/allocation/{a['ID']}/stats")["ResourceUsage"]["CpuStats"]["TotalTicks"]
                         for a in api("/v1/job/webapp/allocations")
                         if a["TaskGroup"] == "db" and a["ClientStatus"] == "running"))
    except Exception:
        return ""


def cpu_vm():
    """Percentuale di CPU usata da ogni client Nomad, in ordine di nome."""
    valori = []
    for n in sorted(api("/v1/nodes"), key=lambda n: n["Name"]):
        try:
            usati = api(f"/v1/client/stats?node_id={n['ID']}")["CPUTicksConsumed"]
            totali = api(f"/v1/node/{n['ID']}")["NodeResources"]["Cpu"]["CpuShares"]
            valori.append(round(100 * usati / totali))
        except Exception:
            valori.append("")
    return valori


def codici_errore(da, a):
    """Conta le risposte con codice >= 400 nel log degli accessi di Nginx."""
    conta = collections.Counter()
    for al in api("/v1/job/load-balancer/allocations"):
        if al["ClientStatus"] != "running":
            continue
        out = subprocess.run(["nomad", "alloc", "logs", al["ID"]],
                             capture_output=True, text=True, errors="replace").stdout
        for riga in out.splitlines():
            m = re.search(r'\[(\S+) \+0000\] "[^"]*" (\d{3}) ', riga)
            if m and int(m.group(2)) >= 400:
                ora = datetime.strptime(m.group(1), "%d/%b/%Y:%H:%M:%S").strftime("%Y/%m/%d %H:%M:%S")
                if da <= ora <= a:
                    conta[m.group(2)] += 1
    return dict(conta)


def conntrack():
    r = subprocess.run(["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=3", args.nodo,
                        "sysctl -n net.netfilter.nf_conntrack_count"],
                       capture_output=True, text=True)
    return r.stdout.strip()


def campione(scrivi, inizio, fase):
    try:
        desiderate, attive = repliche()
        cpu = cpu_web()
    except Exception as e:
        print("  campione saltato:", e)
        return None
    t = round(time.time() - inizio)
    totale = round(sum(cpu))
    media = round(totale / len(cpu)) if cpu else 0
    scrivi.writerow([t, fase, desiderate, attive, totale, media, conntrack(), cpu_db(), *cpu_vm()])
    print(f"  {t:4}s {fase:6} repliche {attive}/{desiderate}  CPU media {media} MHz")
    return t, desiderate, attive


def attendi_minimo():
    print(f"Attendo {args.minimo} repliche...")
    while repliche() != (args.minimo, args.minimo):
        time.sleep(INTERVALLO)
    time.sleep(90)  # oltre il cooldown della politica


def errori_nginx(da, a):
    """Righe di errore dei load balancer nell'intervallo (orari UTC)."""
    righe = []
    for al in api("/v1/job/load-balancer/allocations"):
        if al["ClientStatus"] != "running":
            continue
        out = subprocess.run(["nomad", "alloc", "logs", "-stderr", al["ID"]],
                             capture_output=True, text=True, errors="replace").stdout
        righe += [r for r in out.splitlines() if "[error]" in r and da <= r[:19] <= a]
    return sorted(righe)


def adesso():
    return datetime.now(timezone.utc).strftime("%Y/%m/%d %H:%M:%S")


def numero(testo, etichetta):
    m = re.search(rf"^{etichetta}:\s+([\d.]+)", testo, re.M)
    return m.group(1) if m else "0"


def prova(n):
    nome = f"{datetime.now():%Y%m%d_%H%M%S}_c{args.concorrenza}{'_k' if args.keepalive else ''}"
    cartella = os.path.join("misure", "risultati", nome)
    os.makedirs(cartella)
    attendi_minimo()
    print(f"Prova {n}/{args.ripetizioni}: {cartella}")

    comando = ["ab", "-r", "-t", str(args.durata), "-n", "1000000", "-c", str(args.concorrenza)]
    if args.keepalive:
        comando.append("-k")
    comando.append(args.url)

    campioni = []
    with open(f"{cartella}/campioni.csv", "w", newline="") as fc, open(f"{cartella}/ab.txt", "w") as fa:
        w = csv.writer(fc)
        w.writerow(["secondi", "fase", "desiderate", "attive", "cpu_totale_mhz", "cpu_media_mhz", "conntrack", "cpu_db_mhz",
                    "client1_cpu_pct", "client2_cpu_pct", "client3_cpu_pct"])
        da, inizio = adesso(), time.time()
        ab = subprocess.Popen(comando, stdout=fa, stderr=subprocess.STDOUT)
        while ab.poll() is None:
            campioni.append(campione(w, inizio, "carico"))
            time.sleep(INTERVALLO)
        a = adesso()
        # Dopo il carico: si registra la discesa (massimo 10 minuti).
        fine = time.time()
        while time.time() - fine < 600:
            c = campione(w, inizio, "dopo")
            campioni.append(c)
            if c and c[1] == c[2] == args.minimo:
                break
            time.sleep(INTERVALLO)

    errori = errori_nginx(da, a)
    with open(f"{cartella}/errori_nginx.txt", "w") as f:
        f.write("\n".join(errori) + "\n")

    validi = [c for c in campioni if c]
    massimo = max((c[2] for c in validi), default=0)
    t_massimo = next((c[0] for c in validi if c[2] == massimo), None)
    testo = open(f"{cartella}/ab.txt").read()
    per_intervallo = collections.Counter(r[11:18] + "0" for r in errori)

    righe = [
        f"comando: {' '.join(comando)}",
        f"exit code di ab: {ab.returncode}",
        f"richieste completate: {numero(testo, 'Complete requests')}",
        f"richieste fallite: {numero(testo, 'Failed requests')}",
        f"richieste al secondo: {numero(testo, 'Requests per second')}",
        f"massimo repliche attive: {massimo} (dopo {t_massimo} s)",
        f"errori Nginx: {len(errori)}",
        f"risposte di errore per codice: {codici_errore(da, a)}",
    ] + [f"  {ora} UTC: {q}" for ora, q in sorted(per_intervallo.items())]
    with open(f"{cartella}/riepilogo.txt", "w") as f:
        f.write("\n".join(righe) + "\n")
    print("\n".join(righe))


for n in range(1, args.ripetizioni + 1):
    prova(n)