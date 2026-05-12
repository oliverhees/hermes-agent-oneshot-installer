<div align="center">

# 🤖 Hermes Agent — One-Shot Installer

**Production-ready [Hermes Agent](https://hermes-agent.nousresearch.com) auf einer Hetzner-Cloud-VPS in unter 30 Minuten.**
**Domain, TLS, Login, Hardening — alles automatisiert.**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![ShellCheck](https://img.shields.io/badge/shellcheck-passing-brightgreen)](scripts/)
[![Platform: Ubuntu](https://img.shields.io/badge/server-Ubuntu_22.04%20%7C%2024.04-orange)](https://ubuntu.com)
[![Clients: macOS · Linux · Windows](https://img.shields.io/badge/client-macOS%20%7C%20Linux%20%7C%20Windows-blue)](#-voraussetzungen)

[🇬🇧 English](README.md) · [🇩🇪 Deutsch](README.de.md) · [📖 Deployment-Anleitung](docs/DEPLOYMENT.de.md)

</div>

---

## ⚡ Was das ist

Sechs Bash- und PowerShell-Scripts plus eine Step-by-Step-Anleitung, die aus einer **frischen Hetzner-Cloud-VPS** ein **production-grade [Hermes-Agent-Deployment](https://hermes-agent.nousresearch.com)** machen:

- Eigener **öffentlicher HTTPS-Endpoint** mit gültigem Let's-Encrypt-Zertifikat
- **Login-geschütztes Dashboard** hinter Caddy Basic Auth
- **Gehärteter Server** — Root-SSH aus, nur Key-Auth, fail2ban, Auto-Updates
- **Defense in Depth** — Hetzner Cloud Firewall + UFW + Container-Isolation
- **Automatische Hermes-Installation** mit dem offiziellen Docker-Image, persistente Daten, einfache Updates

Kein Tailscale, kein VPN nötig. Einfach Domain auf die Box zeigen und drei Scripts in der Reihenfolge laufen lassen.

> Gebaut von [Aiianer](https://aiianer.de) für die deutschsprachige AI-Builder-Community — funktioniert aber überall.

---

## 🎯 Was du am Ende hast

```
┌─────────────────────────────────────────────────┐
│  Internet                                       │
│      │ HTTPS (Let's Encrypt, auto-renew)        │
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
│  │  │  UFW: nur 22/80/443 (host-fw)      │  │  │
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

1. **Hetzner Cloud Firewall** — blockt unerwünschten Traffic, bevor er die Box überhaupt erreicht
2. **UFW** — zweite Verteidigungslinie auf dem Host selbst
3. **Caddy + Basic Auth + TLS** — Application-Level Zugriffskontrolle

---

## 🚀 Quick Start (6 Phasen, ~30 Min)

| # | Wo | Was | Script |
|--:|---|---|---|
| 1 | 💻 Lokal | SSH-Key erzeugen | `setup-local-ssh-keygen.sh` (macOS/Linux) / `.ps1` (Windows) |
| 2 | 🌐 Hetzner | Pubkey hochladen, Firewall anlegen, Server bestellen | — (Browser) |
| 3 | 💻 Lokal | SSH-Config schreiben | `setup-local-ssh-config.sh` / `.ps1` |
| 4 | 🖥️ Server | Hardening, Sudo-User anlegen | `harden-server.sh` |
| 5 | 💻 Lokal | DNS-Record setzen | — (Dein DNS-Provider) |
| 6 | 🖥️ Server | Hermes installieren | `install-hermes.sh` |

👉 **Vollständige Schritt-für-Schritt-Anleitung:** [docs/DEPLOYMENT.de.md](docs/DEPLOYMENT.de.md) · [English](docs/DEPLOYMENT.en.md)

### Das Allernötigste

```bash
# 1. Repo lokal klonen
git clone https://github.com/oliverhees/hermes-agent-oneshot-installer.git
cd hermes-agent-oneshot-installer

# 2. SSH-Key generieren
bash scripts/setup-local-ssh-keygen.sh
# → Pubkey in Hetzner Console pasten, Server bestellen, IP notieren

# 3. SSH-Config schreiben
bash scripts/setup-local-ssh-config.sh

# 4. Server härten
scp scripts/harden-server.sh root@hermes:/root/
ssh root@hermes 'bash harden-server.sh'

# 5. DNS-A-Record setzen (bei deinem DNS-Provider) — Propagation abwarten

# 6. Hermes installieren
scp scripts/install-hermes.sh hermes:~/
ssh hermes 'sudo bash install-hermes.sh'
```

Browser auf `https://deine-domain.de` → Login → fertig.

---

## 📋 Voraussetzungen

### Server (wird automatisch eingerichtet)

- Frische **Hetzner-Cloud-VPS** — mindestens **CX22** (2 vCPU, 4 GB RAM)
- **Ubuntu 24.04** Image
- Eine Domain, die du kontrollierst (für das öffentliche Dashboard)
- Hetzner-Account mit Rechten zum Anlegen von SSH-Keys und Firewalls

> Die Scripts funktionieren auch mit Hetzner Robot (Dedicated) und anderen VPS-Providern mit Ubuntu/Debian, aber die Firewall-Sektion nimmt Hetzner Cloud an.

### Lokaler Client

| Plattform | Was du brauchst |
|---|---|
| 🍏 **macOS** | Eingebaut: `ssh`, `ssh-keygen`, `scp`, `dig`, `python3` |
| 🐧 **Linux** | `openssh-client`, `dnsutils`, `python3` |
| 🪟 **Windows** | Windows 10 1809+ oder 11, OpenSSH-Client (default), PowerShell 5.1+ |

**Windows-Alternative:** WSL2 mit Ubuntu — dann läuft die Bash-Variante in WSL.

---

## 🔑 Features

- ⚡ **One-Shot-Installation** — sechs Scripts, end-to-end automatisiert
- 🔒 **Per Default gehärtet** — kein Root-SSH, nur Key-Auth, fail2ban, Auto-Security-Updates
- 🌐 **Echtes HTTPS** — Let's Encrypt mit automatischem Renewal via Caddy
- 🐧 **Cross-Platform** — Bash für macOS/Linux, PowerShell für Windows
- 🛡️ **Defense in Depth** — Hetzner Cloud Firewall + UFW + Container-Isolation
- 📦 **Stateless Container, persistente Daten** — easy Updates ohne Memory-Verlust
- 🔐 **Sinnvolles Secret-Handling** — bcrypt-gehashtes Dashboard-Passwort, isolierte `.env`
- 📖 **Battle-tested Docs** — aus echtem Deployment-Schmerz geboren, Troubleshooting für reale Fehler
- 🌍 **Bilingual** — komplette englische und deutsche Doku

---

## 📁 Repo-Struktur

```
hermes-agent-oneshot-installer/
├── README.md                          ← Englisch
├── README.de.md                       ← Du bist hier
├── LICENSE                            ← MIT
├── CONTRIBUTING.md                    ← Wie du beitragen kannst
├── .gitignore
├── docs/
│   ├── DEPLOYMENT.en.md               ← Vollständige Anleitung (EN)
│   └── DEPLOYMENT.de.md               ← Vollständige Anleitung (DE)
└── scripts/
    ├── setup-local-ssh-keygen.sh      ← Phase 1, macOS/Linux
    ├── setup-local-ssh-keygen.ps1     ← Phase 1, Windows
    ├── setup-local-ssh-config.sh      ← Phase 3, macOS/Linux
    ├── setup-local-ssh-config.ps1     ← Phase 3, Windows
    ├── harden-server.sh               ← Phase 4, Server
    └── install-hermes.sh              ← Phase 6, Server
```

---

## 🛡️ Sicherheits-Lage

Nach erfolgreicher Installation hast du:

### ✅ Gehärtet

- SSH nur über Key-Auth (keine Passwörter)
- Root-SSH gesperrt, `AllowUsers admin` only
- fail2ban aktiv (5 Fails → 1h Ban)
- Unattended Security-Updates eingeschaltet
- UFW + Hetzner Cloud Firewall (nur 22/80/443)
- Hermes-Container läuft als UID 10000 (nicht root)
- Hermes-Ports nicht direkt exposed — nur via Caddy
- TLS via Let's Encrypt (Auto-Renew)
- Dashboard-Login via Caddy Basic Auth (bcrypt-Hash)

### ⚠️ (Noch) nicht enthalten

- **Automatische Backups** — manuelle Anleitung in der Doku; dediziertes `restic`-Script ist geplant
- **Multi-User-Auth** — aktuell ein gemeinsames Passwort; Authelia/Authentik-Integration ist geplant
- **2FA für SSH** — bei Key-Auth-Setups overkill, bewusst weggelassen
- **Intrusion Detection** — fail2ban ist reaktiv; tiefe IDS (auditd, Wazuh) nicht enthalten

Siehe das [Security-Audit in DEPLOYMENT.de.md](docs/DEPLOYMENT.de.md#%EF%B8%8F-security-audit-nach-phase-6) für das vollständige Bild.

---

## 🆘 Troubleshooting

Die drei häufigsten Probleme (vollständige Troubleshooting-Sektion in [DEPLOYMENT.de.md](docs/DEPLOYMENT.de.md)):

1. **"Timeout during connect"** in Caddy-Logs → Hetzner Cloud Firewall ist auf Port 80 UND 443 nicht mit Source `0.0.0.0/0` offen. Port 22 darf eingeschränkt sein, 80 und 443 nicht.
2. **"Permission denied"** bei `.env` → alter Installer hat das Ownership nicht an den Sudo-User übergeben. Fix: `sudo chown admin:admin /opt/hermes-stack/{.env,docker-compose.yml,Caddyfile}` (aktueller Installer macht das automatisch).
3. **"REMOTE HOST IDENTIFICATION HAS CHANGED"** beim Verbinden → vorheriger Server hatte dieselbe IP. Fix: `ssh-keygen -f ~/.ssh/known_hosts -R <server-ip>`.

---

## 🗺️ Roadmap

- [x] One-Shot-Install (SSH → Hardening → Hermes + TLS)
- [x] Cross-Platform (macOS, Linux, Windows)
- [x] Hetzner Cloud Firewall integriert
- [x] Bilinguale Docs (EN/DE)
- [ ] **Backup-Script** mit `restic` zu Hetzner Storage Box
- [ ] **Multi-User-Auth-Layer** (Authelia Drop-In)
- [ ] **Monitoring-Add-on** (Uptime Kuma)
- [ ] **Messaging-Gateway-Setup** (Telegram, Discord, Slack)
- [ ] **Andere VPS-Provider** (Netcup, OVH, DigitalOcean)
- [ ] **CI** mit ShellCheck und PSScriptAnalyzer bei jedem PR

Beiträge für alle Punkte sind herzlich willkommen — siehe [CONTRIBUTING.md](CONTRIBUTING.md).

---

## 🙏 Credits

Dieser Installer wrappt die exzellente Arbeit anderer:

- **[Hermes Agent](https://github.com/NousResearch/hermes-agent)** von [Nous Research](https://nousresearch.com) — der eigentliche Agent
- **[Caddy Server](https://caddyserver.com)** — Reverse Proxy mit magischem TLS
- **[Let's Encrypt](https://letsencrypt.org)** — kostenlose, automatisierte TLS-Zertifikate
- **[Hetzner Cloud](https://www.hetzner.com)** — günstige, zuverlässige europäische VPS

---

## 👋 Über — Aiianer

Gebaut und gepflegt von **Oliver Hees** (alias **Aiianer**) — Tools, Kurse und Content für die deutschsprachige AI-Builder-Community.

Wenn dir dieser Installer geholfen hat, ist die beste Art Danke zu sagen, vorbeizuschauen:

<div align="center">

[![Skool Community](https://img.shields.io/badge/Skool-Aiianer_Community-purple?style=for-the-badge&logo=skool)](https://skool.com/aiianer)
[![YouTube](https://img.shields.io/badge/YouTube-%40aiianer-red?style=for-the-badge&logo=youtube)](https://youtube.com/@aiianer)
[![Website](https://img.shields.io/badge/Website-aiianer.de-blue?style=for-the-badge&logo=safari)](https://aiianer.de)

</div>

- 🎓 **[Skool Community](https://skool.com/aiianer)** — Kurse, Deep-Dives und eine Community von Buildern
- 📺 **[YouTube](https://youtube.com/@aiianer)** — Tutorials und Walkthroughs (zu diesem Installer gibt's auch ein Video!)
- 🌐 **[Website](https://aiianer.de)** — alles andere

---

## 📄 Lizenz

[MIT](LICENSE) — mach was du willst, gib mir aber nicht die Schuld wenn was kaputt geht.

Wenn du forkst oder was draufbaust, ist ein Backlink zu diesem Repo oder ein Shoutout an [@aiianer](https://aiianer.de) nett, aber nicht Pflicht.

---

<div align="center">

**Made with 💛 in Germany · [aiianer.de](https://aiianer.de)**

</div>
