<div align="center">

# 🤖 Hermes Agent — One-Shot Installer

**Production-ready [Hermes Agent](https://hermes-agent.nousresearch.com) on a Hetzner Cloud VPS in under 30 minutes.**
**Domain, TLS, login, hardening — all automated.**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![ShellCheck](https://img.shields.io/badge/shellcheck-passing-brightgreen)](scripts/)
[![Platform: Ubuntu](https://img.shields.io/badge/server-Ubuntu_22.04%20%7C%2024.04-orange)](https://ubuntu.com)
[![Clients: macOS · Linux · Windows](https://img.shields.io/badge/client-macOS%20%7C%20Linux%20%7C%20Windows-blue)](#-prerequisites)

[🇬🇧 English](README.md) · [🇩🇪 Deutsch](README.de.md) · [📖 Deployment Guide](docs/DEPLOYMENT.en.md)

</div>

---

## ⚡ What This Is

Six bash & PowerShell scripts plus a step-by-step guide that turn a **bare Hetzner Cloud VPS** into a **production-grade [Hermes Agent](https://hermes-agent.nousresearch.com) deployment**:

- Your own **public HTTPS endpoint** with a valid Let's Encrypt certificate
- **Login-protected dashboard** behind Caddy Basic Auth
- **Hardened server** — root SSH disabled, key-only auth, fail2ban, auto-updates
- **Defense in depth** — Hetzner Cloud Firewall + UFW + container isolation
- **Automatic Hermes installation** with the official Docker image, persistent data, and easy upgrades

No Tailscale, no VPN required. Just point a domain at the box and run three scripts in order.

> Built by [Aiianer](https://aiianer.de) for the German AI builder community — but works the same anywhere.

---

## 🎯 What You Get

```
┌─────────────────────────────────────────────────┐
│  Internet                                       │
│      │ HTTPS (Let's Encrypt, auto-renew)        │
│      ▼                                          │
│  ╔══════════════════════════════════════════╗   │
│  ║  Hetzner Cloud Firewall                  ║   │
│  ║  (Network layer: only 22/80/443/ICMP)    ║   │
│  ╚══════════════════════════════════════════╝   │
│      │                                          │
│      ▼                                          │
│  ┌──────────────────────────────────────────┐  │
│  │  Server (Hetzner CX22)                   │  │
│  │  ┌────────────────────────────────────┐  │  │
│  │  │  UFW: only 22/80/443 (host fw)     │  │  │
│  │  └──────┬─────────────────────────────┘  │  │
│  │         ▼                                │  │
│  │  ┌────────────┐    ┌──────────────────┐ │  │
│  │  │  Caddy     │───▶│  Hermes Gateway  │ │  │
│  │  │  :80/:443  │    │  :9119 (Dash)    │ │  │
│  │  │  TLS+Auth  │    │  :8642 (API)     │ │  │
│  │  └────────────┘    └──────────────────┘ │  │
│  │       Docker-internal network            │  │
│  └──────────────────────────────────────────┘  │
└─────────────────────────────────────────────────┘
```

**Three layers of protection** for your Hermes Agent:

1. **Hetzner Cloud Firewall** — blocks unwanted traffic before it reaches the box
2. **UFW** — second line of defense on the host itself
3. **Caddy + Basic Auth + TLS** — application-level access control

---

## 🚀 Quick Start (6 phases, ~30 min)

| # | Where | What | Script |
|--:|---|---|---|
| 1 | 💻 Local | Generate SSH key | `setup-local-ssh-keygen.sh` (macOS/Linux) / `.ps1` (Windows) |
| 2 | 🌐 Hetzner | Upload pubkey, create firewall, order server | — (Browser) |
| 3 | 💻 Local | Write SSH config | `setup-local-ssh-config.sh` / `.ps1` |
| 4 | 🖥️ Server | Harden, create sudo user | `harden-server.sh` |
| 5 | 💻 Local | Set DNS record | — (Your DNS provider) |
| 6 | 🖥️ Server | Install Hermes | `install-hermes.sh` |

👉 **Full step-by-step guide:** [docs/DEPLOYMENT.en.md](docs/DEPLOYMENT.en.md) (English) · [docs/DEPLOYMENT.de.md](docs/DEPLOYMENT.de.md) (German)

### Bare minimum

```bash
# 1. Clone the repo locally
git clone https://github.com/oliverhees/hermes-agent-oneshot-installer.git
cd hermes-agent-oneshot-installer

# 2. Generate an SSH key
bash scripts/setup-local-ssh-keygen.sh
# → Paste the public key into Hetzner Console, order a server, note the IP

# 3. Write your SSH config
bash scripts/setup-local-ssh-config.sh

# 4. Harden the server
scp scripts/harden-server.sh root@hermes:/root/
ssh root@hermes 'bash harden-server.sh'

# 5. Set DNS A record (your DNS provider) — wait for propagation

# 6. Install Hermes
scp scripts/install-hermes.sh hermes:~/
ssh hermes 'sudo bash install-hermes.sh'
```

Open `https://your-domain.com` → login → done.

---

## 📋 Prerequisites

### Server (gets set up automatically)

- A fresh **Hetzner Cloud** VPS — minimum **CX22** (2 vCPU, 4 GB RAM)
- **Ubuntu 24.04** image
- A domain you control (for the public dashboard)
- Hetzner account with the ability to create SSH keys and firewalls

> The scripts also work with Hetzner Robot (dedicated) and other VPS providers running Ubuntu/Debian, but the firewall part assumes Hetzner Cloud.

### Local client

| Platform | What you need |
|---|---|
| 🍏 **macOS** | Built-in: `ssh`, `ssh-keygen`, `scp`, `dig`, `python3` |
| 🐧 **Linux** | `openssh-client`, `dnsutils`, `python3` |
| 🪟 **Windows** | Windows 10 1809+ or 11, OpenSSH-Client (default), PowerShell 5.1+ |

**Windows alternative:** WSL2 with Ubuntu — then the bash variant works in WSL.

---

## 🔑 Key Features

- ⚡ **One-shot installation** — six scripts, end-to-end automated
- 🔒 **Hardened by default** — no root SSH, key-only auth, fail2ban, automatic security updates
- 🌐 **Real HTTPS** — Let's Encrypt with automatic renewal via Caddy
- 🐧 **Cross-platform** — bash for macOS/Linux, PowerShell for Windows
- 🛡️ **Defense in depth** — Hetzner Cloud Firewall + UFW + container isolation
- 📦 **Stateless containers, persistent data** — easy upgrades without losing memories
- 🔐 **Sensible secrets handling** — bcrypt-hashed dashboard password, isolated `.env`
- 📖 **Battle-tested docs** — built from real deployment experience, with troubleshooting from real failures
- 🌍 **Bilingual** — full English and German documentation

---

## 📁 What's in This Repo

```
hermes-agent-oneshot-installer/
├── README.md                          ← You are here (English)
├── README.de.md                       ← German version
├── LICENSE                            ← MIT
├── CONTRIBUTING.md                    ← How to contribute
├── .gitignore
├── docs/
│   ├── DEPLOYMENT.en.md               ← Full step-by-step (English)
│   └── DEPLOYMENT.de.md               ← Full step-by-step (German)
└── scripts/
    ├── setup-local-ssh-keygen.sh      ← Phase 1, macOS/Linux
    ├── setup-local-ssh-keygen.ps1     ← Phase 1, Windows
    ├── setup-local-ssh-config.sh      ← Phase 3, macOS/Linux
    ├── setup-local-ssh-config.ps1     ← Phase 3, Windows
    ├── harden-server.sh               ← Phase 4, Server
    └── install-hermes.sh              ← Phase 6, Server
```

---

## 🛡️ Security Posture

After running the full installation, you get:

### ✅ Hardened

- SSH key authentication only (no passwords)
- Root SSH disabled, `AllowUsers admin` only
- fail2ban active (5 fails → 1h ban)
- Unattended security updates enabled
- UFW + Hetzner Cloud Firewall (only 22/80/443)
- Hermes container runs as UID 10000 (not root)
- Hermes ports not directly exposed — only via Caddy
- TLS via Let's Encrypt (auto-renew)
- Dashboard login via Caddy Basic Auth (bcrypt hash)

### ⚠️ Not (yet) included

- **Automated backups** — manual instructions in the guide; dedicated `restic` script is a planned addition
- **Multi-user auth** — currently single shared password; Authelia/Authentik integration is a planned addition
- **2FA for SSH** — overkill for key-auth setups, deliberately skipped
- **Intrusion detection** — fail2ban is reactive; deep IDS (auditd, Wazuh) not included

See [the security audit in DEPLOYMENT.en.md](docs/DEPLOYMENT.en.md#-security-audit-after-phase-6) for the full picture.

---

## 🆘 Troubleshooting

Top three issues people hit (full troubleshooting section in [DEPLOYMENT.en.md](docs/DEPLOYMENT.en.md#-troubleshooting)):

1. **"Timeout during connect"** in Caddy logs → Hetzner Cloud Firewall isn't open on port 80 AND 443 with source `0.0.0.0/0`. Port 22 can be restricted, 80 and 443 cannot.
2. **"Permission denied"** on `.env` → old installer didn't transfer ownership to the sudo user. Fix: `sudo chown admin:admin /opt/hermes-stack/{.env,docker-compose.yml,Caddyfile}` (current installer does this automatically).
3. **"REMOTE HOST IDENTIFICATION HAS CHANGED"** when connecting → previous server used the same IP. Fix: `ssh-keygen -f ~/.ssh/known_hosts -R <server-ip>`.

---

## 🗺️ Roadmap

- [x] One-shot install (SSH → hardening → Hermes + TLS)
- [x] Cross-platform (macOS, Linux, Windows)
- [x] Hetzner Cloud Firewall integration
- [x] Bilingual docs (EN/DE)
- [ ] **Backup script** with `restic` to Hetzner Storage Box
- [ ] **Multi-user auth** layer (Authelia drop-in)
- [ ] **Monitoring** add-on (Uptime Kuma)
- [ ] **Messaging Gateway setup** (Telegram, Discord, Slack)
- [ ] **Other VPS providers** (Netcup, OVH, DigitalOcean)
- [ ] **CI** with shellcheck and PSScriptAnalyzer on every PR

Contributions for any of these are very welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).

---

## 🙏 Credits

This installer wraps the excellent work of others:

- **[Hermes Agent](https://github.com/NousResearch/hermes-agent)** by [Nous Research](https://nousresearch.com) — the actual agent
- **[Caddy Server](https://caddyserver.com)** — reverse proxy with magic TLS
- **[Let's Encrypt](https://letsencrypt.org)** — free, automated TLS certificates
- **[Hetzner Cloud](https://www.hetzner.com)** — affordable, reliable European VPS

---

## 👋 About — Aiianer

Built and maintained by **Oliver Hees** (aka **Aiianer**) — building tools, courses, and content for the German-speaking AI builder community.

If this installer helped you, the best way to say thanks is to come hang out:

<div align="center">

[![Skool Community](https://img.shields.io/badge/Skool-Aiianer_Community-purple?style=for-the-badge&logo=skool)](https://skool.com/aiianer)
[![YouTube](https://img.shields.io/badge/YouTube-%40aiianer-red?style=for-the-badge&logo=youtube)](https://youtube.com/@aiianer)
[![Website](https://img.shields.io/badge/Website-aiianer.de-blue?style=for-the-badge&logo=safari)](https://aiianer.de)

</div>

- 🎓 **[Skool Community](https://skool.com/aiianer)** — courses, deep-dives, and a community of builders
- 📺 **[YouTube](https://youtube.com/@aiianer)** — tutorials and walkthroughs (this installer has its own video!)
- 🌐 **[Website](https://aiianer.de)** — everything else

---

## 📄 License

[MIT](LICENSE) — do whatever you want, just don't blame me if it breaks.

If you fork it or build something on top, a backlink to this repo or a shoutout to [@aiianer](https://aiianer.de) is appreciated but not required.

---

<div align="center">

**Made with 💛 in Germany · [aiianer.de](https://aiianer.de)**

</div>
