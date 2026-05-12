# Hermes Server Deployment — Step-by-Step

From bare Hetzner box to a running Hermes Agent with domain, TLS and login.
**Works for macOS, Linux and Windows as the client.**

Six phases, approximately 25–40 minutes of hands-on time.

---

## 🗺️ Overview

| Phase | Where | What | Script |
|------:|---|---|---|
| 1 | 💻 Local | **Generate SSH key** (pubkey for Hetzner) | `setup-local-ssh-keygen.sh` (Mac/Linux) **or** `.ps1` (Windows) |
| 2 | 🌐 Hetzner Console | Upload pubkey, **create firewall**, order server, note IP | — (Browser) |
| 3 | 💻 Local | **Write SSH config** (with the IP from Phase 2) | `setup-local-ssh-config.sh` (Mac/Linux) **or** `.ps1` (Windows) |
| 4 | 🖥️ Server | Hardening, create sudo user | `harden-server.sh` |
| 5 | 💻 Local | Set & verify DNS record | — (Domain provider) |
| 6 | 🖥️ Server | Install Hermes | `install-hermes.sh` |

**Legend:**
- 💻 Local = your own machine (Mac/Linux/Windows)
- 🌐 Hetzner Console = in the browser
- 🖥️ Server = SSH session to the Hetzner box (always Ubuntu)

> **Important on ordering:** Phase 1 generates the key that you store in the Hetzner Console in Phase 2. Only AFTER Phase 2 do you have a server IP — which you need in Phase 3 for the config entry. Phase 1 and Phase 3 are intentionally separate scripts.

---

## 📋 Local Prerequisites

### 🍏 macOS
Everything already on board:
- Terminal.app or iTerm2
- `ssh`, `ssh-keygen`, `scp`, `dig` — all built-in
- `python3` (for Phase 3) — usually included, else: `xcode-select --install`

Nothing to install. Move on to Phase 1.

### 🐧 Linux
Built-in on most distros. If something is missing:
```bash
# Debian/Ubuntu
sudo apt install openssh-client dnsutils python3

# Fedora/RHEL
sudo dnf install openssh-clients bind-utils python3

# Arch
sudo pacman -S openssh bind-tools python
```

### 🪟 Windows
You need:
- **Windows 10 (Build 1809+) or Windows 11**
- **OpenSSH Client** — default since Win10 1809. Check:
  ```powershell
  Get-WindowsCapability -Online -Name OpenSSH.Client*
  ```
  If "NotPresent", as Admin:
  ```powershell
  Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
  ```
- **PowerShell 5.1+** (built-in) or **PowerShell 7** (recommended, from Microsoft Store)
- **ssh-agent as a service** (one-time, as Admin):
  ```powershell
  Set-Service ssh-agent -StartupType Automatic
  Start-Service ssh-agent
  ```

> **Alternative for Windows users**: If you prefer Linux tooling, install WSL2 (`wsl --install` as Admin, then Ubuntu) and use the Mac/Linux variant in WSL.

---

## Phase 1 — Local: Generate SSH Key

**Where:** On your machine. **Not** on the server.

### 🍏 macOS / 🐧 Linux

```bash
chmod +x setup-local-ssh-keygen.sh
bash setup-local-ssh-keygen.sh
```

### 🪟 Windows (PowerShell)

Open PowerShell (no Admin needed), navigate to the download folder, then:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\setup-local-ssh-keygen.ps1
```

> `Set-ExecutionPolicy` applies only to this one PowerShell session.

### Inputs

| Question | Recommendation |
|---|---|
| Key filename | `hermes_ed25519` (default) |
| Email/comment | your email |
| Passphrase? | **yes** (recommended) |

### What you have afterward

| | macOS/Linux | Windows |
|---|---|---|
| Private key | `~/.ssh/hermes_ed25519` | `%USERPROFILE%\.ssh\hermes_ed25519` |
| Public key | `~/.ssh/hermes_ed25519.pub` | `%USERPROFILE%\.ssh\hermes_ed25519.pub` |

Plus: **public key in the script output** to copy into the Hetzner Console.

> The script does NOT yet write a config entry — we'll do that in Phase 3 once we have the server IP.

---

## Phase 2 — Hetzner Console: Firewall + Order Server

**Where:** [console.hetzner.cloud](https://console.hetzner.cloud) in the browser. *Platform-independent.*

> **Important:** Hetzner has a **network-level firewall** in front of the server, in addition to UFW on the server. We set this up FIRST and attach it directly during server ordering. Defense in depth — blocked traffic never reaches the box.

### 2a. Upload Pubkey

1. **Security → SSH Keys → Add SSH Key**
   - Paste the pubkey from Phase 1 (script output)
   - Name: e.g. "MacBook-Oliver"
   - Save

### 2b. Create Cloud Firewall

2. **Firewalls** (left sidebar) **→ Create Firewall**
3. Name: e.g. `hermes-fw`
4. **Inbound Rules** — add these four (Outbound stays default = everything allowed):

| Source IPs                 | Protocol | Port | Description |
|----------------------------|----------|------|-------------|
| `0.0.0.0/0, ::/0`          | TCP      | 22   | SSH         |
| `0.0.0.0/0, ::/0`          | TCP      | 80   | HTTP (Let's Encrypt) |
| `0.0.0.0/0, ::/0`          | TCP      | 443  | HTTPS       |
| `0.0.0.0/0, ::/0`          | ICMP     | —    | Ping (optional) |

5. **Create Firewall**

> **⚠️ CRITICAL — Port 80 and 443 MUST stay `0.0.0.0/0`!**
>
> Only port 22 (SSH) may optionally be restricted to your home IP.
>
> If you restrict 80 or 443 to your home IP:
> - **Let's Encrypt can't reach your server anymore** → no TLS cert, no HTTPS
> - **Nobody but you can open the dashboard** — defeats the point (community access)
> - If you really only want the dashboard for yourself → use Tailscale or similar instead of a public domain
>
> Hetzner Cloud Firewall is **default-deny inbound**: anything not explicitly listed is blocked. So don't forget any of the three ports.

> **Optional, stricter**: Allow SSH port 22 only from your home IP instead of `0.0.0.0/0`. Advantage: global SSH brute-force scans get blocked at the network level, never reach the server. Disadvantage: if your IP changes (residential DSL!) you lock yourself out — correction is always possible via Hetzner Console in the browser.
>
> Find your home IP: `curl -4 https://api.ipify.org` (on your machine)
> Enter as e.g. `203.0.113.5/32` (the `/32` means "exactly this one IP").

### 2c. Order Server

6. **Servers → Add Server**
   - Location: Falkenstein, Nuremberg, or Helsinki
   - Image: **Ubuntu 24.04**
   - Type: at minimum **CX22** (2 vCPU, 4 GB RAM, 40 GB disk) — Hermes with browser tools needs 4 GB
   - Networking: IPv4 + IPv6 on
   - SSH keys: check your key from 2a
   - **Firewalls: check your `hermes-fw` from 2b**  ← don't forget!
   - Backups: recommended (~20% extra, saves you)
   - Name: e.g. `hermes-prod`
   - **Create & Buy**

7. **Wait ~30 seconds** → copy/note IP from dashboard

> If you forgot the firewall while ordering: no problem. In Hetzner Console → Firewalls → `hermes-fw` → "Apply to" → add your server. Works retroactively.

---

## Phase 3 — Local: Write SSH Config

**Where:** Your machine, back in terminal/PowerShell.

### 🍏 macOS / 🐧 Linux

```bash
chmod +x setup-local-ssh-config.sh
bash setup-local-ssh-config.sh
```

### 🪟 Windows (PowerShell)

```powershell
.\setup-local-ssh-config.ps1
```

### Inputs

| Question | Recommendation |
|---|---|
| Which key? | Choose from list (number) — script auto-finds all keys with `.pub` pair in `~/.ssh/`. Use `c` for custom path. |
| Alias | `hermes` |
| Server IP | from Phase 2c |
| SSH user | `admin` |
| SSH port | `22` |

> **How does the script find keys?**
> It lists every file in `~/.ssh/` that has a matching `.pub` pair — regardless of name. Catches `hermes_ed25519`, `id_ed25519`, `my_key`, `work-server` or any other naming.
> If your key is elsewhere (e.g. `~/keys/special_key`), choose `c` and enter the full path.

### What you have afterward

A clean entry in `~/.ssh/config` (or `%USERPROFILE%\.ssh\config`):

```
Host hermes
    HostName 1.2.3.4
    User admin
    Port 22
    IdentityFile ~/.ssh/hermes_ed25519
    IdentitiesOnly yes
    AddKeysToAgent yes
    UseKeychain yes              # macOS only
    ServerAliveInterval 60
    ServerAliveCountMax 3
```

### Test

```bash
ssh root@hermes
```

Should log in directly without password. The first time you'll get an "Are you sure?" prompt about the host key — confirm with `yes`.

> **Why `root@hermes` and not just `hermes`?**
> The config says `User admin` — but that user doesn't exist on the server yet.
> The `root@` overrides the config entry for this one time.
> After Phase 4 you'll never need `root@` again.

---

## Phase 4 — Server: Hardening

**Where:** SSH session to the server, logged in as root.

### Upload the script

On your machine (works the same on Mac/Linux/Windows):

```bash
scp harden-server.sh root@hermes:/root/
```

### Run it

In the SSH session to root:

```bash
bash harden-server.sh
```

### Inputs

| Question | Recommendation |
|---|---|
| Username | `admin` |
| Sudo password | empty = generated → **WRITE IT DOWN!** |
| SSH port | `22` (keep default, fail2ban protects you) |

### ⚠️ Critical moment: SSH-Hardening confirmation

In the middle of the script you'll be asked whether you could successfully log in as the new user from a **second terminal**.

**Open a second terminal window** on your machine:

- macOS: ⌘+T (new tab) or ⌘+N (new window) in Terminal.app
- Linux: Ctrl+Shift+T or new terminal
- Windows: open a second PowerShell instance

Then in that second window:

```bash
ssh hermes
```

Should log in directly as `admin`.

- ✅ **Works** → answer `yes` in the hardening script
- ❌ **Doesn't work** → answer `no`. The root session stays open, you can check logs and debug.

### What's now secured

- ✅ Sudo user `admin` with your SSH key
- ✅ Root SSH disabled
- ✅ Password SSH disabled (only key-auth)
- ✅ fail2ban running (5 fails → 1h ban)
- ✅ Unattended-upgrades active (security patches)
- ✅ UFW active: 22/80/443 allowed, rest blocked
- ✅ User in `docker` group (for later)

### End the root session

```bash
exit
```

---

## Phase 5 — Local: DNS + Verification

**Where:** Your machine + your DNS provider (INWX, Namecheap, Cloudflare, …).

### 5a. Set DNS record

At your domain provider:
- **Type:** A
- **Name:** `hermes` (or your subdomain of choice)
- **Value:** server IP from Phase 2c
- **TTL:** 300 or default

For IPv6 additionally:
- **Type:** AAAA
- **Name:** `hermes`
- **Value:** IPv6 address from Hetzner dashboard

### 5b. Check DNS propagation

Wait 5–15 minutes, then on your machine:

#### 🍏 macOS / 🐧 Linux

```bash
dig +short hermes.yourdomain.com
# should return the server IP
```

#### 🪟 Windows (PowerShell)

```powershell
Resolve-DnsName hermes.yourdomain.com -Type A
# or simpler:
nslookup hermes.yourdomain.com
```

If empty: not propagated yet. Wait 5 min and retry.

### 5c. Test SSH as admin

```bash
ssh hermes
```

You land in a shell as `admin@hermes-prod`. Stay logged in for Phase 6.

---

## Phase 6 — Server: Install Hermes

**Where:** SSH session to the server, logged in as `admin`.

### Upload the script

On your machine:

```bash
scp install-hermes.sh hermes:~/
```

### Run it

In the SSH session as admin:

```bash
sudo bash install-hermes.sh
```

Enter the sudo password (from Phase 4).

### Inputs

| Question | Recommendation |
|---|---|
| Domain | `hermes.yourdomain.com` |
| Email for Let's Encrypt | your real email |
| Dashboard username | `admin` |
| Dashboard password | empty = generated → **WRITE IT DOWN!** |

### What happens during setup

1. System update (~30 s)
2. Docker install (~1–2 min, if not already there)
3. DNS check (warns if A-record is missing)
4. UFW config
5. Stack files written
6. **Hermes setup wizard** (interactive) — asks for LLM API keys (Anthropic, OpenAI, …). You can also click through empty and add later in `/opt/hermes-stack/hermes-data/.env`.
7. Containers started
8. Let's Encrypt fetches cert (30–60 s after first HTTPS hit)

### Test success

Open browser → `https://hermes.yourdomain.com`

- Browser asks for username/password (Caddy Basic Auth) — enter dashboard credentials
- You land in the Hermes dashboard

---

## 🔓 First Access to the Dashboard

After successful installation:

### Verify both containers are running

```bash
ssh hermes
cd /opt/hermes-stack
docker compose ps
```

Expected: two lines with status `Up`:

```
NAME      STATUS         PORTS
caddy     Up X minutes   0.0.0.0:80->80/tcp, 0.0.0.0:443->443/tcp, ...
hermes    Up X minutes
```

### Check Let's Encrypt status

```bash
docker compose logs caddy | grep -i "certificate obtained"
```

If you see a line with `"msg":"certificate obtained successfully"` → cert is there.
If nothing → wait 30-60s, or `docker compose logs caddy | tail -30` shows what's stuck (usually DNS or Hetzner Firewall).

### What domain did you enter again?

```bash
grep -E '^[a-z]' /opt/hermes-stack/Caddyfile | head -1
```

Shows e.g. `hermes.yourdomain.com {` — that's your URL.

### In the browser

Open `https://<your-domain>` → first comes a **browser login popup** (Caddy Basic Auth):

- Username: `admin` (or whatever you entered during install)
- Password: the long generated string the install script printed at the end

After login → Hermes Dashboard. Tabs: **Status**, **Config**, **Keys**, **Sessions**, **Skills**, **Cron**, **Logs**.

### Use Hermes CLI in the running container

If you prefer to use Hermes from the terminal:

```bash
docker exec -it hermes /opt/hermes/.venv/bin/hermes
```

Spawns a Hermes CLI inside the already-running container — same agent, same memories, same config as the dashboard. Exit with `/exit`, gateway container keeps running.

### Forgot the dashboard password?

The plaintext password isn't stored anywhere (only the bcrypt hash in the Caddyfile). Reset:

```bash
cd /opt/hermes-stack
docker run --rm caddy:2-alpine caddy hash-password --plaintext 'NEW-PASSWORD'
```

Replace the output (`$2a$14$...`) in `Caddyfile` — find the old `basic_auth` line, swap it, then:

```bash
docker compose restart caddy
```

---

## 🎯 What You Have at the End

```
┌─────────────────────────────────────────────────┐
│  Internet                                       │
│      │ HTTPS (Let's Encrypt)                    │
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

**Three layers of protection** for your Hermes:

1. **Hetzner Cloud Firewall** — blocks at the Hetzner datacenter, before the box
2. **UFW** — second line on the box itself
3. **Caddy + Basic Auth + TLS** — application-level

| Component | Where | Access |
|---|---|---|
| Hetzner Cloud Firewall | Hetzner datacenter | Controlled via Hetzner Console |
| Dashboard | `https://hermes.yourdomain.com` | Basic Auth |
| Hermes Gateway | Container `hermes`, internal | only via Caddy |
| Caddy Reverse Proxy | Container `caddy`, ports 80/443 | public |
| Hermes data | `/opt/hermes-stack/hermes-data` | only as `admin` or root |
| TLS certs | `/opt/hermes-stack/caddy-data` | auto-renew |
| Server login | `ssh hermes` | only your key |

---

## 🛠️ Day-2 Operations

All commands here run on the server (after `ssh hermes`), platform-independent.

### View logs
```bash
ssh hermes
cd /opt/hermes-stack
docker compose logs -f                  # all
docker compose logs -f hermes           # only agent
docker compose logs -f caddy            # only TLS/proxy
```

### Status
```bash
docker compose ps
```

### Hermes CLI in the running container
```bash
docker exec -it hermes /opt/hermes/.venv/bin/hermes
```

### Update
```bash
cd /opt/hermes-stack
docker compose pull
docker compose up -d
```

### Stop/start the stack
```bash
docker compose stop      # stop everything
docker compose start     # start everything
docker compose restart   # restart
```

### Backup (manual, simple)

On the server:
```bash
sudo tar czf /tmp/hermes-backup-$(date +%F).tar.gz /opt/hermes-stack/hermes-data
```

Download to your machine:

**macOS/Linux:**
```bash
scp 'hermes:/tmp/hermes-backup-*.tar.gz' ./local-backups/
```

**Windows (PowerShell):**
```powershell
scp 'hermes:/tmp/hermes-backup-*.tar.gz' .\local-backups\
```

> A dedicated backup script with `restic` is coming separately.

---

## 🆘 Troubleshooting

### "https://... unreachable / certificate error"
```bash
ssh hermes
cd /opt/hermes-stack
docker compose logs caddy | tail -50
```

Typical causes:
- **DNS not yet propagated** → repeat Phase 5b check
- **A-record wrong** → compare server IP vs. DNS record
- **Hetzner Cloud Firewall blocks 80/443** → Console → Firewalls → `hermes-fw` → Inbound Rules. All three ports (22, 80, 443) present? Source `0.0.0.0/0`?
- **UFW blocks** → on the server: `sudo ufw status`. Should show 22, 80, 443 as ALLOW.

### "TLS certificate not issued" — deep diagnostics

If `docker compose logs caddy` shows "Timeout during connect (likely firewall problem)", Let's Encrypt couldn't reach you from outside.

**3-step diagnosis:**

1. **Is Caddy listening internally?** (on the server)
   ```bash
   sudo ss -tlnp | grep -E ':80|:443'
   ```
   Expected: four lines (`0.0.0.0:80`, `0.0.0.0:443`, `[::]:80`, `[::]:443`), all with `docker-proxy`.

2. **Does external traffic arrive?** (on your local machine)
   ```bash
   curl -v -I --max-time 10 http://hermes.yourdomain.com
   curl -v -I --max-time 10 https://hermes.yourdomain.com
   ```
   - HTTP test: expected `HTTP/1.1 308 Permanent Redirect`
   - HTTPS test: expected `HTTP/2 401` (Basic-Auth challenge) or `HTTP/2 200`
   - `Connection timed out` → port closed from outside

3. **Check Hetzner Cloud Firewall**
   Console → Firewalls → your firewall → Inbound Rules. **Both ports 80 AND 443 need source `0.0.0.0/0`** — even if 80 works (= Let's Encrypt gets through), 443 can still be closed. That's a separate rule.

**Force cert renewal** (after DNS and firewall are correct):
```bash
cd /opt/hermes-stack
docker compose restart caddy
docker compose logs -f caddy
```

You'll see a sequence like:
```
"msg":"obtaining certificate"
"msg":"trying to solve challenge","challenge_type":"http-01"
"msg":"served key authentication"   (several lines from Let's Encrypt IPs)
"msg":"authorization finalized"
"msg":"certificate obtained successfully"
```

### "Let's Encrypt rate limit" — if you tried too often

Let's Encrypt limits **5 failed authorizations per hostname per hour**. Symptom in logs:
```
"detail":"Error finalizing order :: too many failed authorizations recently"
```

Caddy automatically switches to **ZeroSSL** as fallback CA — that'll give you a browser-accepted cert just the same. Logs then show `ca: https://acme.zerossl.com/v2/DV90` instead of LE.

If ZeroSSL also complains: wait 1h, fix firewall/DNS in the meantime, **don't** keep `restart`ing. Otherwise you lose both providers briefly.

### "Login won't accept my password"
The `Caddyfile` contains the bcrypt **hash**, not the password. Generate a new hash:
```bash
docker run --rm caddy:2-alpine caddy hash-password --plaintext 'new-password'
```
Replace the output in `/opt/hermes-stack/Caddyfile`, then:
```bash
docker compose restart caddy
```

### "hermes container won't start"
```bash
docker compose logs hermes | head -50
```

Often: permissions on `hermes-data`. Fix:
```bash
sudo chown -R 10000:10000 /opt/hermes-stack/hermes-data
docker compose restart hermes
```

### "SSH no longer works"
If you still have a root session open (or a second admin session):
```bash
sudo tail /var/log/auth.log
sudo ufw status
sudo fail2ban-client status sshd
sudo cat /etc/ssh/sshd_config.d/99-hardening.conf
```

In emergencies: via Hetzner Console → Console (KVM web terminal with root login via the Hetzner password the console shows). Works even when SSH is completely dead.

> If the Hetzner Cloud Firewall is blocking (e.g. you locked SSH to your home IP and your IP changed): Console → Firewalls → `hermes-fw` → Inbound Rules → adjust source IP for port 22 (set to `0.0.0.0/0` for emergency, restrict later).

### "Windows: ssh hermes says 'Permission denied (publickey)'"

Most likely causes:
1. **Key in wrong location** — Windows OpenSSH expects `%USERPROFILE%\.ssh\`. If your key is elsewhere:
   ```powershell
   notepad "$env:USERPROFILE\.ssh\config"
   # IdentityFile must point correctly
   ```
2. **ssh-agent not running** — as Admin:
   ```powershell
   Set-Service ssh-agent -StartupType Automatic
   Start-Service ssh-agent
   ssh-add "$env:USERPROFILE\.ssh\hermes_ed25519"
   ```
3. **NTFS ACLs too open** — the key must be readable only by you:
   ```powershell
   icacls "$env:USERPROFILE\.ssh\hermes_ed25519" /inheritance:r /grant:r "${env:USERNAME}:F"
   ```

### "Add API key later"
```bash
ssh hermes
sudo nano /opt/hermes-stack/hermes-data/.env
# Enter key, save
cd /opt/hermes-stack
docker compose restart hermes
```

### "Wrong server IP entered / rewrite config"
Run Phase 3 again — the script detects the existing host entry and asks if you want to overwrite it.

### "docker compose ps says: open /opt/hermes-stack/.env: permission denied"

Happens with old installations where `install-hermes.sh` didn't yet have the `SUDO_USER` fix. Meaning: stack directory and `.env` are owned by `root`, the `admin` user can't read them. Fix:

```bash
sudo chown admin:admin /opt/hermes-stack
sudo chown admin:admin /opt/hermes-stack/{.env,docker-compose.yml,Caddyfile}
```

(Data subdirectories `hermes-data/`, `caddy-data/`, `caddy-config/` should NOT be chowned — they must keep their container-user ownership.)

Current version of `install-hermes.sh` handles this automatically.

### "REMOTE HOST IDENTIFICATION HAS CHANGED!" on SSH/SCP

Classic when you get a Hetzner IP that someone had before — the old host identity is still in your `~/.ssh/known_hosts`. Fix:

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

Then reconnect and confirm the new fingerprint with `yes`.

**Paranoid variant** (recommended if you want to be sure it's not MITM): Open Hetzner Console → Server → **Console** (KVM web terminal), log in as root, then:
```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```
The fingerprint must match what SSH showed you locally. If identical → safe.

---

## 📋 Checklist

Before production use:

- [ ] SSH key has a passphrase
- [ ] Hetzner Cloud Firewall `hermes-fw` is attached to the server (Inbound: 22, 80, 443)
- [ ] Sudo password noted (password manager!)
- [ ] Dashboard password noted
- [ ] `ssh root@hermes` fails (= root SSH really off)
- [ ] `ssh hermes` works
- [ ] `https://hermes.yourdomain.com` shows Basic-Auth popup
- [ ] After login: dashboard visible
- [ ] DNS record also set for AAAA (IPv6)
- [ ] Hetzner backups enabled
- [ ] LLM API keys configured in Hermes
- [ ] First backup of `/opt/hermes-stack/hermes-data` saved locally

---

## 🚀 Next Steps

What can come as extensions:

1. **Backup automation** — `restic` to Hetzner Storage Box, daily via cron
2. **Multi-user auth** — Authelia/Authentik in front of Caddy (shared login for multiple tools), or the advanced variant: fork Hermes Workspace with Better Auth integrated
3. **Monitoring** — Uptime Kuma as an additional container, pings to your Telegram/Discord
4. **Hermes Messaging Gateway** — connect Telegram/Discord/Slack bot so Hermes is also reachable chat-side

---

## 🛡️ Security Audit after Phase 6

Once the stack is running, an honest look at what you've actually secured — and what not.

### ✅ What's secured

**Server layer:**
- SSH only via key-auth (passwords off)
- Root SSH completely disabled, only `admin` via `AllowUsers`
- fail2ban against SSH brute-force (5 fails → 1h ban)
- Unattended-upgrades for security patches
- UFW as host firewall (only 22/80/443)
- Hetzner Cloud Firewall in front (network layer)

**Application layer:**
- TLS via Let's Encrypt (valid cert, auto-renewal)
- Caddy Basic Auth in front of dashboard
- Hermes container runs as UID 10000 (not root)
- Hermes ports not directly exposed — only reachable via Caddy

### ⚠️ What's open — sorted by risk

#### High — should address

**1. No backups**
Hetzner snapshots (if enabled) are emergency-only — daily, same provider, whole VM. You want your own, granular, external backups. At least manual, better daily automated.

Quick manual backup:
```bash
ssh hermes
sudo tar czf /tmp/hermes-backup-$(date +%F).tar.gz \
    /opt/hermes-stack/hermes-data \
    /opt/hermes-stack/Caddyfile \
    /opt/hermes-stack/docker-compose.yml \
    /opt/hermes-stack/.env
```
Then download locally:
```bash
scp 'hermes:/tmp/hermes-backup-*.tar.gz' ~/Backups/
```
→ For production use: dedicated `restic` setup recommended (coming as a separate script).

**2. Clean bash history**
If you entered plaintext passwords directly in the shell (e.g. `caddy hash-password --plaintext 'mypw'`), they're now in `~/.bash_history`. Check:
```bash
grep -E "hash-password|password|secret" ~/.bash_history
```
Clean up:
```bash
# Remove specific lines:
history -d <line-number>
# Or wipe completely:
cat /dev/null > ~/.bash_history && history -c
```

**3. Hermes has single-password auth**
Basic Auth = one shared password for everyone. As long as you're the only user, OK. As soon as you share the password, you need multi-user auth (Authelia or Authentik in front of Caddy → per-person logins with optional 2FA).

#### Medium — good to know

**4. SSH key passphrase**
If your private key has no passphrase and your laptop is stolen → server compromised. Test:
```bash
ssh hermes
```
If you're **not** asked for a passphrase → key has no protection. Solution: re-run Phase 1 with a new passphrased key, remove old key from server.

**5. LLM API keys in `.env`**
`/opt/hermes-stack/hermes-data/.env` contains API keys in plaintext. Mode 600 protects from other users — but anyone with root or who compromises the container sees everything. Backups must be encrypted (restic does this by default).

#### Low — conscious tradeoffs

**6. SSH on port 22**
More brute-force scans than port 2222, but key-auth + fail2ban + Cloud Firewall catch everything. Port-change is security by obscurity, real value is small. Leave on 22.

**7. No 2FA for SSH**
Optional with key-auth. I'd skip for personal setups.

**8. Docker container has outbound internet**
Hermes can call anywhere (LLM APIs, browser tool, skills loading from net). If a skill is compromised, data could exfiltrate. Mitigation: only install skills from trusted sources.

### 🎯 Recommendation: next three steps in order

1. **Set up backups** (immediately, manual or via `restic` script)
2. **Check & clean bash history** (30 seconds of work)
3. **Multi-user auth (Authelia)**, **once you share the password** — overkill before that

### Bottom line

For single-user operation, this setup is **production-ready**. The typical attack vectors (SSH brute, port scanning, cert spoofing, default passwords) are all closed.

The remaining risks aren't in the "server gets hacked" territory anymore but in data loss (Hetzner outage, operator error, ransomware). **For that you need backups, not more hardening.**

---

## 📦 File Inventory

| File | Used in | Who needs it |
|---|---|---|
| `setup-local-ssh-keygen.sh` | Phase 1 — local | macOS + Linux |
| `setup-local-ssh-keygen.ps1` | Phase 1 — local | Windows |
| `setup-local-ssh-config.sh` | Phase 3 — local | macOS + Linux |
| `setup-local-ssh-config.ps1` | Phase 3 — local | Windows |
| `harden-server.sh` | Phase 4 — server | everyone (runs on Linux box) |
| `install-hermes.sh` | Phase 6 — server | everyone (runs on Linux box) |
| `DEPLOYMENT.en.md` / `.de.md` | as reference | you :) |
