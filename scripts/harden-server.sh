#!/usr/bin/env bash
# ============================================================
#  Server-Hardening-Script
#  Für frisch bestellte Ubuntu/Debian-Boxen (Hetzner, Hetzner
#  Cloud, Netcup, Hostinger, ...). EINMAL als root ausführen.
#
#  Was es tut:
#   1. Sudo-User mit SSH-Key (vom Root kopiert) anlegen
#   2. User in 'sudo' und 'docker' Gruppe stecken
#   3. fail2ban + unattended-upgrades installieren
#   4. SSH absichern (kein Root-Login, kein Passwort-Login)
#   5. UFW vorbereiten (22/80/443)
# ============================================================

set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()  { echo -e "${RED}[ERR ]${NC}  $*" >&2; }
ask()  { echo -e "${BLUE}[?   ]${NC}  $*"; }
hr()   { echo "------------------------------------------------------------"; }

clear
cat <<'BANNER'
  ╔═══════════════════════════════════════════════════════╗
  ║          Server-Hardening — einmalig als root         ║
  ║   Erstellt Sudo-User, sperrt Root-SSH, fail2ban etc.  ║
  ╚═══════════════════════════════════════════════════════╝
BANNER
echo

# --- Root-Check --------------------------------------------
if [[ $EUID -ne 0 ]]; then
    err "Bitte als root ausführen — auf der frischen Hetzner-Box bist du das nach SSH-Login automatisch."
    exit 1
fi

# --- TTY-Check ---------------------------------------------
if [[ ! -t 0 ]]; then
    if [[ -t 1 ]] && [[ -r /dev/tty ]]; then
        exec </dev/tty
    else
        err "Kein TTY — bitte als 'bash harden-server.sh' aufrufen, nicht piped."
        exit 1
    fi
fi

# --- Vorflug: Root muss SSH-Keys haben! --------------------
if [[ ! -s /root/.ssh/authorized_keys ]]; then
    err "Root hat keine authorized_keys — das heißt du loggst dich per Passwort ein."
    err "Bei Hetzner: Server stoppen, Snapshot machen, neu mit SSH-Key bestellen."
    err "Sonst sperrst du dich gleich aus. Abbruch."
    exit 1
fi

KEY_COUNT=$(grep -cE "^(ssh-|ecdsa-|sk-)" /root/.ssh/authorized_keys || echo 0)
log "Root hat $KEY_COUNT SSH-Key(s) in authorized_keys ✓"

# ============================================================
# 1) User-Konfig
# ============================================================
hr
log "Schritt 1/5: Sudo-User anlegen"
hr

ask "Username für den neuen Sudo-User [admin]:"
read -r NEW_USER
NEW_USER=${NEW_USER:-admin}

# Sanity-Check auf Username
if ! [[ "$NEW_USER" =~ ^[a-z][a-z0-9_-]{1,31}$ ]]; then
    err "Username ungültig (nur a-z, 0-9, _ und -, beginnend mit Buchstaben)"
    exit 1
fi

if id "$NEW_USER" &>/dev/null; then
    warn "User '$NEW_USER' existiert schon — Konfig wird trotzdem aktualisiert"
    USER_EXISTS=1
else
    USER_EXISTS=0
fi

# Sudo-Passwort (für sudo-Prompts, nicht für SSH)
ask "Sudo-Passwort für '$NEW_USER' setzen? (leer = generieren, empfohlen):"
read -rs USER_PASS
echo
if [[ -z "$USER_PASS" ]]; then
    USER_PASS=$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)
    GENERATED_PASS=1
else
    GENERATED_PASS=0
fi

# SSH-Port (optional, default: bleiben)
ask "SSH-Port ändern? Default 22, anders nur wenn du weißt was du tust [22]:"
read -r SSH_PORT
SSH_PORT=${SSH_PORT:-22}
if ! [[ "$SSH_PORT" =~ ^[0-9]+$ ]] || [[ "$SSH_PORT" -lt 1 ]] || [[ "$SSH_PORT" -gt 65535 ]]; then
    err "SSH-Port ungültig"
    exit 1
fi

# ============================================================
# 2) User anlegen
# ============================================================
hr
log "Schritt 2/5: User & SSH-Key"
hr

if [[ "$USER_EXISTS" -eq 0 ]]; then
    adduser --disabled-password --gecos "" "$NEW_USER"
    log "User '$NEW_USER' angelegt"
fi

# Passwort setzen (für sudo)
echo "${NEW_USER}:${USER_PASS}" | chpasswd
log "Sudo-Passwort gesetzt"

# Sudo-Gruppe
usermod -aG sudo "$NEW_USER"
log "User in Gruppe 'sudo'"

# Docker-Gruppe vorbereiten (falls nicht vorhanden, anlegen)
if ! getent group docker >/dev/null; then
    groupadd docker
    log "Gruppe 'docker' angelegt"
fi
usermod -aG docker "$NEW_USER"
log "User in Gruppe 'docker' (greift nach nächstem Login)"

# SSH-Verzeichnis + Key kopieren
USER_HOME=$(eval echo "~$NEW_USER")
install -d -m 700 -o "$NEW_USER" -g "$NEW_USER" "$USER_HOME/.ssh"
cp /root/.ssh/authorized_keys "$USER_HOME/.ssh/authorized_keys"
chown "$NEW_USER:$NEW_USER" "$USER_HOME/.ssh/authorized_keys"
chmod 600 "$USER_HOME/.ssh/authorized_keys"
log "SSH-Key(s) nach $USER_HOME/.ssh/authorized_keys kopiert"

# ============================================================
# 3) System-Hardening
# ============================================================
hr
log "Schritt 3/5: System-Hardening"
hr

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

log "fail2ban installieren..."
apt-get install -y -qq fail2ban
systemctl enable --now fail2ban

# Sane defaults für SSH-Schutz
cat > /etc/fail2ban/jail.local <<EOF
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
port = ${SSH_PORT}
EOF
systemctl restart fail2ban
log "fail2ban läuft (5 Versuche → 1h Ban)"

log "unattended-upgrades installieren..."
apt-get install -y -qq unattended-upgrades apt-listchanges
dpkg-reconfigure -f noninteractive unattended-upgrades >/dev/null 2>&1 || true
log "Automatische Security-Updates aktiv"

# UFW vorbereiten (noch nicht enabled — passiert in install-hermes.sh)
apt-get install -y -qq ufw
ufw --force default deny incoming >/dev/null
ufw --force default allow outgoing >/dev/null
ufw allow "${SSH_PORT}/tcp" comment 'SSH' >/dev/null
ufw allow 80/tcp comment 'HTTP' >/dev/null
ufw allow 443/tcp comment 'HTTPS' >/dev/null
ufw --force enable >/dev/null
log "UFW aktiv: ${SSH_PORT}/tcp, 80/tcp, 443/tcp offen"

# ============================================================
# 4) SSH absichern — KRITISCHER SCHRITT
# ============================================================
hr
log "Schritt 4/5: SSH-Daemon absichern"
hr

warn "Jetzt kommt der gefährliche Teil: Root-Login wird gleich gesperrt."
warn "Bevor wir das tun, MUSST du den neuen User in einem ZWEITEN Terminal testen!"
echo
echo "  Mach jetzt in einem anderen Terminal:"
echo
echo "      ssh -p ${SSH_PORT} ${NEW_USER}@$(curl -sf https://api.ipify.org 2>/dev/null || echo 'DEINE-SERVER-IP')"
echo
echo "  Wenn das funktioniert, kommst du wieder hier her und bestätigst."
echo "  Wenn nicht, lass DIESE Session offen und debugge."
echo
ask "Konntest du dich erfolgreich als '$NEW_USER' einloggen? [yes/no]"
read -r CONFIRM
if [[ "$CONFIRM" != "yes" ]]; then
    warn "Abgebrochen vor SSH-Hardening — alles andere ist erledigt."
    warn "User '$NEW_USER' existiert, Key liegt drin, fail2ban läuft."
    warn "Du kannst Root-SSH später manuell sperren in /etc/ssh/sshd_config"
    exit 0
fi

# Backup sshd_config
cp /etc/ssh/sshd_config "/etc/ssh/sshd_config.backup.$(date +%Y%m%d-%H%M%S)"
log "Backup: /etc/ssh/sshd_config.backup.*"

# Drop-in-Config statt Haupt-File modifizieren (überlebt Updates besser)
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<EOF
# Hardening durch harden-server.sh
Port ${SSH_PORT}
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
ChallengeResponseAuthentication no
UsePAM yes
X11Forwarding no
PrintMotd no
ClientAliveInterval 300
ClientAliveCountMax 2
AllowUsers ${NEW_USER}
EOF
log "Hardening-Config: /etc/ssh/sshd_config.d/99-hardening.conf"

# Syntax-Check vor Reload (sonst sperrt man sich aus)
if ! sshd -t; then
    err "sshd Config-Test fehlgeschlagen — Hardening NICHT angewendet"
    rm /etc/ssh/sshd_config.d/99-hardening.conf
    exit 1
fi

systemctl reload ssh || systemctl reload sshd
log "SSH-Daemon neu geladen ✓"

# ============================================================
# 5) Zusammenfassung
# ============================================================
hr
log "Schritt 5/5: Fertig"
hr

echo
echo "============================================================"
echo "  ✅  Server gehärtet!"
echo "============================================================"
echo
echo "  👤 User:           $NEW_USER"
if [[ "$GENERATED_PASS" -eq 1 ]]; then
echo "  🔑 Sudo-Passwort:  $USER_PASS"
echo "                     ← BITTE JETZT NOTIEREN! (für sudo-Prompts)"
fi
echo "  🚪 SSH-Port:       $SSH_PORT"
echo "  🚫 Root-Login:     gesperrt"
echo "  🚫 Passwort-Login: gesperrt (nur SSH-Key)"
echo "  🛡️  fail2ban:       läuft (5 fails → 1h ban)"
echo "  🔄 Auto-Updates:   aktiv (Security-Patches)"
echo "  🔥 UFW:            aktiv (SSH + 80/443)"
echo
echo "------------------------------------------------------------"
echo "  Nächster Schritt:"
echo "------------------------------------------------------------"
echo "    1. Aus dieser Root-Session ausloggen"
echo "    2. Neu einloggen als:"
echo "         ssh -p ${SSH_PORT} ${NEW_USER}@$(curl -sf https://api.ipify.org 2>/dev/null || echo 'SERVER-IP')"
echo "    3. Auf dem Server install-hermes.sh hochladen + ausführen:"
echo "         sudo bash install-hermes.sh"
echo
warn "Die Root-Session bleibt offen, falls was schiefging. NICHT schließen,"
warn "bevor du in einem neuen Terminal als '$NEW_USER' eingeloggt bist."
echo
