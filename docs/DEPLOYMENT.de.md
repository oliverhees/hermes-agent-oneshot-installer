# Hermes Server Deployment — Step-by-Step

Von leerer Hetzner-Box bis laufendem Hermes mit Domain, TLS und Login.
**Funktioniert für macOS, Linux und Windows als Client.**

Sechs Phasen, ca. 25–40 Minuten Hands-On.

---

## 🗺️ Übersicht

| Phase | Wo | Was | Script |
|------:|---|---|---|
| 1 | 💻 Lokal | **SSH-Key erzeugen** (Pubkey für Hetzner) | `setup-local-ssh-keygen.sh` (Mac/Linux) **oder** `.ps1` (Windows) |
| 2 | 🌐 Hetzner Console | Pubkey hochladen, **Firewall anlegen**, Server bestellen, IP notieren | — (Browser) |
| 3 | 💻 Lokal | **SSH-Config schreiben** (mit der IP aus Phase 2) | `setup-local-ssh-config.sh` (Mac/Linux) **oder** `.ps1` (Windows) |
| 4 | 🖥️ Server | Hardening, Sudo-User anlegen | `harden-server.sh` |
| 5 | 💻 Lokal | DNS-Record setzen & verifizieren | — (Domain-Provider) |
| 6 | 🖥️ Server | Hermes installieren | `install-hermes.sh` |

**Legende:**
- 💻 Lokal = dein eigener Rechner (Mac/Linux/Windows)
- 🌐 Hetzner Console = im Browser
- 🖥️ Server = SSH-Session auf der Hetzner-Box (immer Ubuntu)

> **Wichtig zur Reihenfolge:** Phase 1 erzeugt den Key, den du in Phase 2 in der Hetzner Console hinterlegst. Erst NACH Phase 2 hast du eine Server-IP — die brauchst du dann in Phase 3 für den Config-Eintrag. Phase 1 und Phase 3 sind absichtlich getrennte Scripts.

---

## 📋 Lokale Voraussetzungen

### 🍏 macOS
Alles bereits an Bord:
- Terminal.app oder iTerm2
- `ssh`, `ssh-keygen`, `scp`, `dig` — alle eingebaut
- `python3` (für Phase 3) — meist eingebaut, sonst: `xcode-select --install`

Nichts zu installieren. Weiter zu Phase 1.

### 🐧 Linux
Auf den meisten Distros eingebaut. Falls was fehlt:
```bash
# Debian/Ubuntu
sudo apt install openssh-client dnsutils python3

# Fedora/RHEL
sudo dnf install openssh-clients bind-utils python3

# Arch
sudo pacman -S openssh bind-tools python
```

### 🪟 Windows
Du brauchst:
- **Windows 10 (Build 1809+) oder Windows 11**
- **OpenSSH-Client** — Default seit Win10 1809. Check:
  ```powershell
  Get-WindowsCapability -Online -Name OpenSSH.Client*
  ```
  Falls "NotPresent", als Admin:
  ```powershell
  Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
  ```
- **PowerShell 5.1+** (eingebaut) oder **PowerShell 7** (empfohlen, aus dem Microsoft Store)
- **ssh-agent als Service starten** (einmalig, als Admin):
  ```powershell
  Set-Service ssh-agent -StartupType Automatic
  Start-Service ssh-agent
  ```

> **Alternative für Windows-User**: Wer lieber Linux-Tools nutzen will: WSL2 installieren (`wsl --install` als Admin, dann Ubuntu) und ab dann die Mac/Linux-Variante in WSL nehmen.

---

## Phase 1 — Lokal: SSH-Key erzeugen

**Wo:** Auf deinem Rechner. **Nicht** auf dem Server.

### 🍏 macOS / 🐧 Linux

```bash
chmod +x setup-local-ssh-keygen.sh
bash setup-local-ssh-keygen.sh
```

### 🪟 Windows (PowerShell)

PowerShell öffnen (kein Admin), ins Download-Verzeichnis wechseln, dann:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\setup-local-ssh-keygen.ps1
```

> `Set-ExecutionPolicy` gilt nur für diese eine PowerShell-Session.

### Eingaben

| Frage | Empfehlung |
|---|---|
| Key-Dateiname | `hermes_ed25519` (default) |
| Email/Comment | deine E-Mail |
| Passphrase? | **ja** (empfohlen) |

### Was hinterher da ist

| | macOS/Linux | Windows |
|---|---|---|
| Private Key | `~/.ssh/hermes_ed25519` | `%USERPROFILE%\.ssh\hermes_ed25519` |
| Public Key | `~/.ssh/hermes_ed25519.pub` | `%USERPROFILE%\.ssh\hermes_ed25519.pub` |

Plus: **Public Key im Script-Output** zum Kopieren in die Hetzner Console.

> Das Script schreibt JETZT noch keinen Config-Eintrag — den machen wir in Phase 3, wenn wir die Server-IP haben.

---

## Phase 2 — Hetzner Console: Firewall + Server bestellen

**Wo:** [console.hetzner.cloud](https://console.hetzner.cloud) im Browser. *Plattform-unabhängig.*

> **Wichtig:** Hetzner hat eine **netzwerk-seitige Firewall** vor dem Server, zusätzlich zu UFW auf dem Server. Die richten wir ZUERST ein und hängen sie dann beim Server-Bestellen direkt dran. Defense in Depth — geblockter Traffic erreicht die Box gar nicht erst.

### 2a. Pubkey hochladen

1. **Security → SSH Keys → Add SSH Key**
   - Pubkey aus Phase 1 (Script-Output) einfügen
   - Name: z.B. "MacBook-Oliver"
   - Speichern

### 2b. Cloud Firewall anlegen

2. **Firewalls** (linke Sidebar) **→ Create Firewall**
3. Name: z.B. `hermes-fw`
4. **Inbound Rules** — diese vier hinzufügen (Outbound bleibt Default = alles erlaubt):

| Source IPs                 | Protocol | Port | Description |
|----------------------------|----------|------|-------------|
| `0.0.0.0/0, ::/0`          | TCP      | 22   | SSH         |
| `0.0.0.0/0, ::/0`          | TCP      | 80   | HTTP (Let's Encrypt) |
| `0.0.0.0/0, ::/0`          | TCP      | 443  | HTTPS       |
| `0.0.0.0/0, ::/0`          | ICMP     | —    | Ping (optional) |

5. **Create Firewall**

> **⚠️ KRITISCH — Port 80 und 443 MÜSSEN `0.0.0.0/0` bleiben!**
>
> Nur Port 22 (SSH) darf optional auf deine Heim-IP eingeschränkt werden.
>
> Falls du 80 oder 443 auf deine Heim-IP einschränkst:
> - **Let's Encrypt erreicht deinen Server nicht mehr** → kein TLS-Zert, keine HTTPS
> - **Niemand außer dir kann das Dashboard öffnen** — das widerspricht dem Sinn der Sache (Community-Zugriff)
> - Falls du das Dashboard wirklich nur für dich brauchst → nutze Tailscale o.ä. statt einer Public-Domain
>
> Hetzner Cloud Firewall ist **default-deny inbound**: was nicht explizit als Regel drin steht, ist zu. Vergiss also keine der drei Ports.

> **Optional, schärfer**: SSH-Port 22 nur von deiner Heim-IP erlauben statt `0.0.0.0/0`. Vorteil: weltweite SSH-Brute-Force-Scans werden auf Netzwerk-Ebene geblockt, treffen den Server gar nicht. Nachteil: wenn deine IP wechselt (Privat-DSL!), sperrst du dich aus — Korrektur geht aber jederzeit per Hetzner Console im Browser.
>
> Heim-IP rausfinden: `curl -4 https://api.ipify.org` (auf deinem Rechner)
> Eintragen z.B. als `203.0.113.5/32` (das `/32` heißt "genau diese eine IP").

### 2c. Server bestellen

6. **Servers → Add Server**
   - Location: Falkenstein, Nürnberg oder Helsinki
   - Image: **Ubuntu 24.04**
   - Type: mindestens **CX22** (2 vCPU, 4 GB RAM, 40 GB Disk) — Hermes mit Browser-Tools braucht 4 GB
   - Networking: IPv4 + IPv6 an
   - SSH keys: deinen aus 2a anhaken
   - **Firewalls: deinen `hermes-fw` aus 2b anhaken**  ← nicht vergessen!
   - Backups: empfohlen (kostet ~20 % extra, rettet dich)
   - Name: z.B. `hermes-prod`
   - **Create & Buy**

7. **~30 Sekunden warten** → IP-Adresse aus dem Dashboard kopieren/notieren

> Falls du die Firewall beim Bestellen vergessen hast: kein Drama. In der Hetzner Console → Firewalls → `hermes-fw` → "Apply to" → deinen Server hinzufügen. Geht auch nachträglich.

---

## Phase 3 — Lokal: SSH-Config schreiben

**Wo:** Dein Rechner, zurück im Terminal/PowerShell.

### 🍏 macOS / 🐧 Linux

```bash
chmod +x setup-local-ssh-config.sh
bash setup-local-ssh-config.sh
```

### 🪟 Windows (PowerShell)

```powershell
.\setup-local-ssh-config.ps1
```

### Eingaben

| Frage | Empfehlung |
|---|---|
| Welcher Key? | per Liste auswählen (Nummer) — Script findet automatisch alle Keys mit `.pub`-Pendant in `~/.ssh/`. `c` für eigenen Pfad. |
| Alias | `hermes` |
| Server-IP | aus Phase 2c |
| SSH-User | `admin` |
| SSH-Port | `22` |

> **Wie findet das Script die Keys?**
> Es listet jede Datei in `~/.ssh/` auf, die ein passendes `.pub`-Pendant hat — egal wie sie heißt. Das fängt sowohl `hermes_ed25519` als auch `id_ed25519`, `mein_key`, `work-server` oder beliebige andere Namen.
> Falls dein Key woanders liegt (z.B. `~/keys/special_key`), wähl `c` und gib den vollen Pfad an.

### Was hinterher da ist

Ein sauberer Eintrag in `~/.ssh/config` (bzw. `%USERPROFILE%\.ssh\config`):

```
Host hermes
    HostName 1.2.3.4
    User admin
    Port 22
    IdentityFile ~/.ssh/hermes_ed25519
    IdentitiesOnly yes
    AddKeysToAgent yes
    UseKeychain yes              # nur auf macOS
    ServerAliveInterval 60
    ServerAliveCountMax 3
```

### Test

```bash
ssh root@hermes
```

Sollte direkt einloggen, ohne Passwort. Beim ersten Mal kommt eine "Are you sure?"-Frage zum Host-Key — mit `yes` bestätigen.

> **Warum `root@hermes` und nicht nur `hermes`?**
> Die Config sagt `User admin` — den gibt's auf dem Server aber noch nicht.
> Das `root@` overrided den Config-Eintrag für dieses eine Mal.
> Nach Phase 4 brauchst du `root@` nie wieder.

---

## Phase 4 — Server: Hardening

**Wo:** SSH-Session zum Server, eingeloggt als root.

### Script hochladen

Auf deinem Rechner (funktioniert auf Mac/Linux/Windows gleich):

```bash
scp harden-server.sh root@hermes:/root/
```

### Ausführen

In der SSH-Session zu root:

```bash
bash harden-server.sh
```

### Eingaben

| Frage | Empfehlung |
|---|---|
| Username | `admin` |
| Sudo-Passwort | leer = generiert → **NOTIEREN!** |
| SSH-Port | `22` (lass Standard, fail2ban schützt dich) |

### ⚠️ Kritischer Moment: SSH-Hardening-Bestätigung

Mittendrin im Script kommt die Frage, ob du dich erfolgreich als neuer User in einem **zweiten Terminal** einloggen konntest.

**Zweites Terminal-Fenster** auf deinem Rechner öffnen:

- macOS: ⌘+T (neues Tab) oder ⌘+N (neues Fenster) in Terminal.app
- Linux: Strg+Shift+T oder neues Terminal
- Windows: zweite PowerShell-Instanz öffnen

Dann in dem zweiten Fenster:

```bash
ssh hermes
```

Sollte direkt als `admin` einloggen.

- ✅ **Funktioniert** → im Hardening-Script `yes` antworten
- ❌ **Funktioniert nicht** → `no` antworten. Die Root-Session bleibt offen, du kannst Logs checken und debuggen.

### Was danach abgesichert ist

- ✅ Sudo-User `admin` mit deinem SSH-Key
- ✅ Root-SSH gesperrt
- ✅ Passwort-SSH gesperrt (nur Key-Auth)
- ✅ fail2ban läuft (5 Fails → 1 h Ban)
- ✅ Unattended-upgrades aktiv (Security-Patches)
- ✅ UFW aktiv: SSH/80/443 offen, Rest blockiert
- ✅ User in `docker`-Gruppe (für später)

### Root-Session beenden

```bash
exit
```

---

## Phase 5 — Lokal: DNS + Verifikation

**Wo:** Dein Rechner + dein DNS-Provider (INWX, Namecheap, Cloudflare, …).

### 5a. DNS-Record setzen

Bei deinem Domain-Provider:
- **Typ:** A
- **Name:** `hermes` (oder Subdomain deiner Wahl)
- **Wert:** Server-IP aus Phase 2c
- **TTL:** 300 oder Default

Bei IPv6 zusätzlich:
- **Typ:** AAAA
- **Name:** `hermes`
- **Wert:** IPv6-Adresse aus Hetzner-Dashboard

### 5b. DNS-Propagation prüfen

5–15 Minuten warten, dann auf deinem Rechner:

#### 🍏 macOS / 🐧 Linux

```bash
dig +short hermes.deinedomain.de
# sollte die Server-IP zurückgeben
```

#### 🪟 Windows (PowerShell)

```powershell
Resolve-DnsName hermes.deinedomain.de -Type A
# oder simpler:
nslookup hermes.deinedomain.de
```

Falls leer: noch nicht propagiert. 5 Min warten und nochmal.

### 5c. SSH als admin testen

```bash
ssh hermes
```

Du landest in einer Shell als `admin@hermes-prod`. Bleib für Phase 6 eingeloggt.

---

## Phase 6 — Server: Hermes installieren

**Wo:** SSH-Session zum Server, eingeloggt als `admin`.

### Script hochladen

Auf deinem Rechner:

```bash
scp install-hermes.sh hermes:~/
```

### Ausführen

In der SSH-Session als admin:

```bash
sudo bash install-hermes.sh
```

Sudo-Passwort eingeben (das aus Phase 4).

### Eingaben

| Frage | Empfehlung |
|---|---|
| Domain | `hermes.deinedomain.de` |
| Email für Let's Encrypt | deine echte E-Mail |
| Dashboard-Username | `admin` |
| Dashboard-Passwort | leer = generiert → **NOTIEREN!** |

### Was während des Setups passiert

1. System-Update (~30 s)
2. Docker-Install (~1–2 min, falls noch nicht da)
3. DNS-Check (warnt, falls A-Record fehlt)
4. UFW-Konfig
5. Stack-Dateien schreiben
6. **Hermes-Setup-Wizard** (interaktiv) — fragt nach LLM-API-Keys (Anthropic, OpenAI, …). Kannst du auch leer durchklicken und später in `/opt/hermes-stack/hermes-data/.env` eintragen.
7. Container starten
8. Let's Encrypt holt Zert (30–60 s nach erstem HTTPS-Aufruf)

### Erfolg testen

Browser öffnen → `https://hermes.deinedomain.de`

- Browser fragt nach Username/Passwort (Caddy Basic Auth) — die Dashboard-Credentials eingeben
- Du landest im Hermes-Dashboard

---

## 🔓 Erster Zugriff aufs Dashboard

Nach erfolgreicher Installation:

### Verifizieren, dass beide Container laufen

```bash
ssh hermes
cd /opt/hermes-stack
docker compose ps
```

Erwartet: zwei Zeilen mit Status `Up`:

```
NAME      STATUS         PORTS
caddy     Up X minutes   0.0.0.0:80->80/tcp, 0.0.0.0:443->443/tcp, ...
hermes    Up X minutes
```

### Let's-Encrypt-Status checken

```bash
docker compose logs caddy | grep -i "certificate obtained"
```

Wenn du eine Zeile mit `"msg":"certificate obtained successfully"` siehst → Cert ist da.
Wenn nichts kommt → 30-60s warten, oder `docker compose logs caddy | tail -30` zeigt was klemmt (meist DNS oder Hetzner-Firewall).

### Welche Domain hast du nochmal eingegeben?

```bash
grep -E '^[a-z]' /opt/hermes-stack/Caddyfile | head -1
```

Zeigt z.B. `hermes.deinedomain.de {` — das ist deine URL.

### Im Browser

Öffne `https://<deine-domain>` → es kommt **erst ein Browser-Login-Popup** (das ist Caddy Basic Auth):

- Username: `admin` (oder was du beim Install eingegeben hast)
- Passwort: das, was das Install-Script am Ende ausgegeben hat — der lange generierte String

Nach Login → Hermes-Dashboard. Tabs: **Status**, **Config**, **Keys**, **Sessions**, **Skills**, **Cron**, **Logs**.

### Hermes-CLI im laufenden Container nutzen

Wenn du Hermes lieber im Terminal benutzen willst:

```bash
docker exec -it hermes /opt/hermes/.venv/bin/hermes
```

Spawnt eine Hermes-CLI im bereits laufenden Container — selber Agent, selbe Memories, selbe Konfig wie das Dashboard. Mit `/exit` raus, Gateway-Container läuft weiter.

### Dashboard-Passwort vergessen?

Klartext-Passwort ist nirgends gespeichert (nur der bcrypt-Hash im Caddyfile). Neu setzen:

```bash
cd /opt/hermes-stack
docker run --rm caddy:2-alpine caddy hash-password --plaintext 'NEUES-PASSWORT'
```

Output (`$2a$14$...`) im `Caddyfile` ersetzen — alte `basic_auth`-Zeile rausnehmen, neue rein, dann:

```bash
docker compose restart caddy
```

---

## 🎯 Was du am Ende hast

```
┌─────────────────────────────────────────────────┐
│  Internet                                       │
│      │ HTTPS (Let's Encrypt)                    │
│      ▼                                          │
│  ╔══════════════════════════════════════════╗   │
│  ║  Hetzner Cloud Firewall                  ║   │
│  ║  (Netzwerk-Layer: nur 22/80/443/ICMP)    ║   │
│  ╚══════════════════════════════════════════╝   │
│      │                                          │
│      ▼                                          │
│  ┌──────────────────────────────────────────┐  │
│  │  Server (Hetzner CX22)                   │  │
│  │  ┌────────────────────────────────────┐  │  │
│  │  │  UFW: nur 22/80/443 (host-firewall)│  │  │
│  │  └──────┬─────────────────────────────┘  │  │
│  │         ▼                                │  │
│  │  ┌────────────┐    ┌──────────────────┐ │  │
│  │  │  Caddy     │───▶│  Hermes Gateway  │ │  │
│  │  │  :80/:443  │    │  :9119 (Dash)    │ │  │
│  │  │  TLS+Auth  │    │  :8642 (API)     │ │  │
│  │  └────────────┘    └──────────────────┘ │  │
│  │       Docker-internes Netz               │  │
│  └──────────────────────────────────────────┘  │
└─────────────────────────────────────────────────┘
```

**Drei Schutzebenen** vor deinem Hermes:

1. **Hetzner Cloud Firewall** — netzwerk-seitig, blockt schon im Hetzner-Datacenter vor der Box
2. **UFW** — host-seitig, zweite Verteidigungslinie auf der Box selbst
3. **Caddy + Basic Auth + TLS** — application-seitig

| Komponente | Wo | Zugriff |
|---|---|---|
| Hetzner Cloud Firewall | Hetzner-Datacenter | Steuerung über Hetzner Console |
| Dashboard | `https://hermes.deinedomain.de` | Basic Auth |
| Hermes Gateway | Container `hermes`, intern | nur via Caddy |
| Caddy Reverse Proxy | Container `caddy`, Port 80/443 | öffentlich |
| Hermes-Daten | `/opt/hermes-stack/hermes-data` | nur als `admin` oder root |
| TLS-Zerts | `/opt/hermes-stack/caddy-data` | auto-renew |
| Server-Login | `ssh hermes` | nur dein Key |

---

## 🛠️ Day-2 Operations

Alle Befehle in dieser Sektion laufen auf dem Server (also nach `ssh hermes`), sind plattform-unabhängig.

### Logs anschauen
```bash
ssh hermes
cd /opt/hermes-stack
docker compose logs -f                  # alle
docker compose logs -f hermes           # nur Agent
docker compose logs -f caddy            # nur TLS/Proxy
```

### Status
```bash
docker compose ps
```

### Hermes-CLI im laufenden Container
```bash
docker exec -it hermes /opt/hermes/.venv/bin/hermes
```

### Update
```bash
cd /opt/hermes-stack
docker compose pull
docker compose up -d
```

### Stack stoppen/starten
```bash
docker compose stop      # alles stoppen
docker compose start     # alles starten
docker compose restart   # neu starten
```

### Backup (manuell, simpel)

Auf dem Server:
```bash
sudo tar czf /tmp/hermes-backup-$(date +%F).tar.gz /opt/hermes-stack/hermes-data
```

Auf deinem Rechner herunterladen:

**macOS/Linux:**
```bash
scp 'hermes:/tmp/hermes-backup-*.tar.gz' ./local-backups/
```

**Windows (PowerShell):**
```powershell
scp 'hermes:/tmp/hermes-backup-*.tar.gz' .\local-backups\
```

> Ein dediziertes Backup-Script mit `restic` kommt separat.

---

## 🆘 Troubleshooting

### "https://… nicht erreichbar / Zertifikatsfehler"
```bash
ssh hermes
cd /opt/hermes-stack
docker compose logs caddy | tail -50
```

Typische Ursachen:
- **DNS noch nicht propagiert** → Phase-5b-Check wiederholen
- **A-Record falsch** → Server-IP vs. DNS-Record vergleichen
- **Hetzner Cloud Firewall blockt 80/443** → Console → Firewalls → `hermes-fw` → Inbound Rules checken. Sind alle drei Ports (22, 80, 443) drin? Source `0.0.0.0/0`?
- **UFW blockt** → auf dem Server: `sudo ufw status`. Sollte 22, 80, 443 als ALLOW zeigen.

### "TLS-Zertifikat wird nicht ausgestellt" — Tiefen-Diagnose

Wenn `docker compose logs caddy` Meldungen wie "Timeout during connect (likely firewall problem)" zeigt, ist Let's Encrypt von außen nicht durchgekommen.

**3-Schritte-Diagnose:**

1. **Hört Caddy intern?** (auf dem Server)
   ```bash
   sudo ss -tlnp | grep -E ':80|:443'
   ```
   Erwartet: vier Zeilen (`0.0.0.0:80`, `0.0.0.0:443`, `[::]:80`, `[::]:443`), alle mit `docker-proxy`.

2. **Kommt von außen was an?** (auf deinem lokalen Rechner)
   ```bash
   curl -v -I --max-time 10 http://hermesdemo.paione.de
   curl -v -I --max-time 10 https://hermesdemo.paione.de
   ```
   - HTTP-Test: erwartet `HTTP/1.1 308 Permanent Redirect`
   - HTTPS-Test: erwartet `HTTP/2 401` (Basic-Auth-Challenge) oder `HTTP/2 200`
   - `Connection timed out` → Port von außen dicht

3. **Hetzner Cloud Firewall checken**
   Console → Firewalls → deine Firewall → Inbound Rules. **BEIDE Ports 80 und 443 brauchen Source `0.0.0.0/0`** — auch wenn 80 funktioniert (= Let's Encrypt kommt durch), kann 443 immer noch dicht sein. Das ist eine separate Regel.

**Cert-Neuauslösung erzwingen** (wenn DNS und Firewall jetzt stimmen):
```bash
cd /opt/hermes-stack
docker compose restart caddy
docker compose logs -f caddy
```

Du siehst dann eine Sequenz wie:
```
"msg":"obtaining certificate"
"msg":"trying to solve challenge","challenge_type":"http-01"
"msg":"served key authentication"   (mehrere Zeilen von Let's-Encrypt-IPs)
"msg":"authorization finalized"
"msg":"certificate obtained successfully"
```

### "Let's Encrypt rate limit" — wenn du zu oft probiert hast

Let's Encrypt limitiert auf **5 fehlgeschlagene Authorizations pro Hostname pro Stunde**. Symptom in den Logs:
```
"detail":"Error finalizing order :: too many failed authorizations recently"
```

Caddy switcht dann automatisch auf **ZeroSSL** als Fallback-CA (Backup), das kriegt dir genauso ein Browser-akzeptiertes Zert. Logs zeigen dann `ca: https://acme.zerossl.com/v2/DV90` statt LE.

Wenn auch ZeroSSL meckert: 1 h warten, in der Zeit Firewall/DNS fixen, **nicht** immer wieder `restart`en. Sonst verlierst du beide Provider kurzzeitig.

### "Login akzeptiert mein Passwort nicht"
Im `Caddyfile` steht der bcrypt-**Hash**, nicht das Passwort. Neuen Hash generieren:
```bash
docker run --rm caddy:2-alpine caddy hash-password --plaintext 'neues-passwort'
```
Den Output in `/opt/hermes-stack/Caddyfile` ersetzen, dann:
```bash
docker compose restart caddy
```

### "hermes-Container startet nicht"
```bash
docker compose logs hermes | head -50
```

Häufig: Permissions auf `hermes-data`. Fix:
```bash
sudo chown -R 10000:10000 /opt/hermes-stack/hermes-data
docker compose restart hermes
```

### "SSH funktioniert nicht mehr"
Wenn du eine Root-Session noch offen hast (oder eine zweite admin-Session):
```bash
sudo tail /var/log/auth.log
sudo ufw status
sudo fail2ban-client status sshd
sudo cat /etc/ssh/sshd_config.d/99-hardening.conf
```

Im Notfall: über Hetzner Console → Console (KVM-Webterminal mit Root-Login via Hetzner-Password, das die Console anzeigt). Funktioniert auch wenn SSH komplett tot ist.

> Falls die Hetzner Cloud Firewall blockt (z.B. wenn du SSH auf deine Heim-IP gelockt hast und deine IP gewechselt ist): Console → Firewalls → `hermes-fw` → Inbound Rules → Source-IP für Port 22 anpassen (zur Not auf `0.0.0.0/0` setzen, später wieder einschränken).

### "Windows: ssh hermes sagt 'Permission denied (publickey)'"

Wahrscheinlichste Ursachen:
1. **Key liegt am falschen Ort** — Windows-OpenSSH erwartet `%USERPROFILE%\.ssh\`. Wenn dein Key woanders liegt:
   ```powershell
   notepad "$env:USERPROFILE\.ssh\config"
   # IdentityFile muss korrekt zeigen
   ```
2. **ssh-agent läuft nicht** — als Admin:
   ```powershell
   Set-Service ssh-agent -StartupType Automatic
   Start-Service ssh-agent
   ssh-add "$env:USERPROFILE\.ssh\hermes_ed25519"
   ```
3. **NTFS-ACLs zu offen** — der Key darf nur für dich lesbar sein:
   ```powershell
   icacls "$env:USERPROFILE\.ssh\hermes_ed25519" /inheritance:r /grant:r "${env:USERNAME}:F"
   ```

### "API-Key später nachtragen"
```bash
ssh hermes
sudo nano /opt/hermes-stack/hermes-data/.env
# Key eintragen, speichern
cd /opt/hermes-stack
docker compose restart hermes
```

### "Falsche Server-IP eingetragen / Config neu schreiben"
Phase 3 nochmal ausführen — das Script erkennt den bestehenden Host-Eintrag und fragt, ob du ihn überschreiben willst.

### "docker compose ps sagt: open /opt/hermes-stack/.env: permission denied"

Tritt auf bei alten Installationen, bei denen das `install-hermes.sh` noch nicht den `SUDO_USER`-Fix hatte. Heißt: das Stack-Verzeichnis und die `.env` gehören `root`, der `admin`-User darf nicht ran. Fix:

```bash
sudo chown admin:admin /opt/hermes-stack
sudo chown admin:admin /opt/hermes-stack/{.env,docker-compose.yml,Caddyfile}
```

(Daten-Unterverzeichnisse `hermes-data/`, `caddy-data/`, `caddy-config/` NICHT chownen — die müssen weiter ihren Container-Usern gehören.)

Aktuelle Version von `install-hermes.sh` macht das automatisch beim Setup.

### "REMOTE HOST IDENTIFICATION HAS CHANGED!" beim SSH/SCP

Klassisch wenn du eine Hetzner-IP bekommst, die schon mal jemand hatte — die alte Host-Identität liegt noch in deiner `~/.ssh/known_hosts`. Fix:

**Mac/Linux:**
```bash
ssh-keygen -f ~/.ssh/known_hosts -R <server-ip>
ssh-keygen -f ~/.ssh/known_hosts -R hermes
```

**Windows (PowerShell):**
```powershell
ssh-keygen -f "$env:USERPROFILE\.ssh\known_hosts" -R <server-ip>
ssh-keygen -f "$env:USERPROFILE\.ssh\known_hosts" -R hermes
```

Danach nochmal verbinden, mit `yes` neuen Fingerprint bestätigen.

**Paranoid-Variante** (empfohlen wenn du sicher gehen willst, dass es kein MITM ist): In Hetzner Console → Server → **Console** (KVM-Webterminal) öffnen, als root einloggen, dort:
```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```
Der Fingerprint muss mit dem übereinstimmen, den dir SSH lokal angezeigt hat. Wenn identisch → safe.

---

## 📋 Checkliste

Vor Production-Einsatz:

- [ ] SSH-Key hat Passphrase
- [ ] Hetzner Cloud Firewall `hermes-fw` ist am Server angehängt (Inbound: 22, 80, 443)
- [ ] Sudo-Passwort notiert (Passwortmanager!)
- [ ] Dashboard-Passwort notiert
- [ ] `ssh root@hermes` failed (= Root-SSH wirklich aus)
- [ ] `ssh hermes` funktioniert
- [ ] `https://hermes.deinedomain.de` zeigt Basic-Auth-Popup
- [ ] Nach Login: Dashboard sichtbar
- [ ] DNS-Record auch für AAAA (IPv6) gesetzt
- [ ] Hetzner Backups aktiviert
- [ ] LLM-API-Keys in Hermes konfiguriert
- [ ] Erstes Backup von `/opt/hermes-stack/hermes-data` lokal gespeichert

---

## 🚀 Nächste Schritte

Was als Erweiterung kommen kann:

1. **Backup-Automation** — `restic` zu Hetzner Storage Box, täglich per cron
2. **Multi-User-Auth** — Authelia/Authentik vor Caddy (gemeinsamer Login für mehrere Tools), oder die fortgeschrittene Variante: Hermes-Workspace mit Better Auth forken und integrieren
3. **Monitoring** — Uptime Kuma als zusätzlicher Container, Pings an deine Telegram/Discord
4. **Hermes Messaging Gateway** — Telegram/Discord/Slack-Bot anbinden, sodass Hermes auch chat-side erreichbar ist

---

## 🛡️ Security-Audit nach Phase 6

Nachdem der Stack läuft, lohnt sich ein ehrlicher Blick auf was du wirklich abgesichert hast — und was nicht.

### ✅ Was sicher ist

**Server-Layer:**
- SSH nur über Key-Auth (Passwörter aus)
- Root-SSH komplett gesperrt, nur `admin` über `AllowUsers`
- fail2ban gegen SSH-Brute-Force (5 Fails → 1 h Ban)
- Unattended-upgrades für Security-Patches
- UFW als Host-Firewall (nur 22/80/443)
- Hetzner Cloud Firewall davor (Netzwerk-Layer)

**Application-Layer:**
- TLS via Let's Encrypt (gültiges Cert, Auto-Renewal)
- Caddy Basic Auth vor dem Dashboard
- Hermes-Container läuft als UID 10000 (nicht root)
- Hermes-Ports nicht direkt exposed — nur via Caddy erreichbar

### ⚠️ Was offen ist — nach Risiko sortiert

#### Hoch — solltest du angehen

**1. Backups fehlen**
Hetzner-Snapshots (falls aktiviert) sind eine Notlösung — täglich, beim selben Provider, ganze VM. Du willst eigene, granulare, externe Backups. Mindestens manuell, besser täglich automatisiert.

Manueller Quick-Backup:
```bash
ssh hermes
sudo tar czf /tmp/hermes-backup-$(date +%F).tar.gz \
    /opt/hermes-stack/hermes-data \
    /opt/hermes-stack/Caddyfile \
    /opt/hermes-stack/docker-compose.yml \
    /opt/hermes-stack/.env
```
Dann lokal herunterladen:
```bash
scp 'hermes:/tmp/hermes-backup-*.tar.gz' ~/Backups/
```
→ Für produktiven Einsatz: dediziertes `restic`-Setup empfohlen (kommt als separates Script).

**2. Bash-History säubern**
Falls du Klartext-Passwörter direkt in der Shell eingegeben hast (z.B. `caddy hash-password --plaintext 'meinpw'`), steht das jetzt in `~/.bash_history`. Check:
```bash
grep -E "hash-password|password|secret" ~/.bash_history
```
Bereinigen:
```bash
# Einzelne Zeilen entfernen:
history -d <zeilennummer>
# Oder komplett wegwerfen:
cat /dev/null > ~/.bash_history && history -c
```

**3. Hermes hat Single-Password-Auth**
Basic Auth = ein gemeinsames Passwort für alle. Solange du der einzige Nutzer bist, OK. Sobald du das Passwort teilst, brauchst du Multi-User-Auth (Authelia oder Authentik vor Caddy → eigene Logins pro Person mit optional 2FA).

#### Mittel — gut zu wissen

**4. SSH-Key-Passphrase**
Wenn dein Private Key keine Passphrase hat und dein Laptop geklaut wird → Server kompromittiert. Test:
```bash
ssh hermes
```
Wenn du **nicht** nach Passphrase gefragt wirst → Key ohne Schutz. Lösung: in Phase 1 neuen Key mit Passphrase erzeugen, alten vom Server entfernen.

**5. LLM-API-Keys im `.env`**
`/opt/hermes-stack/hermes-data/.env` enthält API-Keys im Klartext. Mode 600 schützt vor anderen Usern — aber wer Root hat oder den Container kapert, sieht alles. Backups müssen verschlüsselt sein (restic macht das standardmäßig).

#### Niedrig — bewusste Kompromisse

**6. SSH auf Port 22**
Mehr Brute-Force-Scans als bei Port 2222, aber Key-Auth + fail2ban + Cloud-Firewall fangen alles ab. Port-Wechsel ist Security-by-Obscurity, bringt real wenig. Lass auf 22.

**7. Kein 2FA für SSH**
Bei Key-Auth optional. Würde ich für persönliche Setups skippen.

**8. Docker-Container hat Outbound-Internet**
Hermes kann beliebig raus rufen (LLM-APIs, Web-Browser-Tool, Skills laden). Bei Skill-Kompromittierung könnte Daten exfiltriert werden. Mitigation: nur Skills aus vertrauenswürdigen Quellen.

### 🎯 Empfehlung: nächste drei Schritte in der Reihenfolge

1. **Backup einrichten** (sofort, manuell oder per `restic`-Script)
2. **Bash-History prüfen + säubern** (30 Sekunden Arbeit)
3. **Multi-User-Auth (Authelia)**, **sobald du das Passwort teilst** — vorher overkill

### Bottom Line

Für Single-User-Betrieb ist das Setup **production-ready**. Die typischen Angriffsvektoren (SSH-Brute, Port-Scanning, Cert-Spoofing, Default-Passwörter) sind alle dicht.

Die nächsten Risiken liegen nicht mehr im "Server wird gehackt"-Bereich, sondern bei Datenverlust (Hetzner-Outage, Bedienfehler, Ransomware). **Dafür brauchst du Backups, nicht mehr Hardening.**

---

## 📦 Datei-Inventar

| Datei | Wo benutzt | Wer braucht's |
|---|---|---|
| `setup-local-ssh-keygen.sh` | Phase 1 — lokal | macOS + Linux |
| `setup-local-ssh-keygen.ps1` | Phase 1 — lokal | Windows |
| `setup-local-ssh-config.sh` | Phase 3 — lokal | macOS + Linux |
| `setup-local-ssh-config.ps1` | Phase 3 — lokal | Windows |
| `harden-server.sh` | Phase 4 — Server | alle (läuft auf Linux-Box) |
| `install-hermes.sh` | Phase 6 — Server | alle (läuft auf Linux-Box) |
| `DEPLOYMENT.md` | als Referenz | du :) |
