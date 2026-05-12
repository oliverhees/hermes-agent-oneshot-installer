#!/usr/bin/env bash
# ============================================================
#  Hermes Agent — One-Shot-Installer
#  Docker + Caddy (TLS) + Domain + Basic-Auth-Dashboard
#  Tested: Ubuntu 22.04 / 24.04, Debian 12
# ============================================================

set -euo pipefail

# --- Farben ------------------------------------------------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()  { echo -e "${RED}[ERR ]${NC}  $*" >&2; }
ask()  { echo -e "${BLUE}[?   ]${NC}  $*"; }
hr()   { echo "------------------------------------------------------------"; }

# --- Banner ------------------------------------------------
clear
cat <<'BANNER'
  _   _                                  _                    _   
 | | | |   ___   _ __   _ __ ___    ___ ( ) _ __     ___   __| |  
 | |_| |  / _ \ | '__| | '_ ` _ \  / _ \|/ | '__|   / _ \ / _` |  
 |  _  | |  __/ | |    | | | | | ||  __/   | |     |  __/| (_| |  
 |_| |_|  \___| |_|    |_| |_| |_| \___|   |_|      \___| \__,_|  

         Docker + Domain + TLS Installer
BANNER
echo

# --- Root-Check --------------------------------------------
if [[ $EUID -ne 0 ]]; then
    err "Bitte als root ausführen:  sudo bash $0"
    exit 1
fi

# --- OS-Check ----------------------------------------------
if [[ ! -f /etc/os-release ]] || ! grep -qiE "ubuntu|debian" /etc/os-release; then
    warn "Skript ist für Ubuntu/Debian getestet — bei dir was anderes."
    ask "Trotzdem fortfahren? [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
fi

# --- TTY für interaktive Eingaben sicherstellen ------------
# Falls Skript via `curl | bash` aufgerufen wird, kommt stdin nicht vom Terminal.
if [[ ! -t 0 ]]; then
    if [[ -t 1 ]] && [[ -r /dev/tty ]]; then
        exec </dev/tty
    else
        err "Kein TTY für interaktive Eingaben verfügbar."
        err "Bitte herunterladen + ausführen statt curl|bash:"
        err "  wget <URL> && sudo bash install-hermes.sh"
        exit 1
    fi
fi

# ============================================================
# 1) Interaktive Konfiguration
# ============================================================
hr
log "Schritt 1/8: Konfiguration"
hr

ask "Domain (z.B. hermes.deinedomain.de):"
read -r DOMAIN
[[ -z "$DOMAIN" ]] && { err "Domain darf nicht leer sein"; exit 1; }

ask "Email für Let's Encrypt (für Zert-Renewal-Warnungen):"
read -r EMAIL
[[ -z "$EMAIL" ]] && { err "Email darf nicht leer sein"; exit 1; }

ask "Username für Dashboard-Login [admin]:"
read -r ADMIN_USER
ADMIN_USER=${ADMIN_USER:-admin}

ask "Passwort für Dashboard-Login (leer = automatisch generieren):"
read -rs ADMIN_PASS
echo
if [[ -z "$ADMIN_PASS" ]]; then
    ADMIN_PASS=$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-20)
    GENERATED_PASS=1
else
    GENERATED_PASS=0
fi

STACK_DIR="/opt/hermes-stack"
if [[ -d "$STACK_DIR" ]]; then
    warn "$STACK_DIR existiert schon!"
    ask "Überschreiben? Die Daten in $STACK_DIR/hermes-data bleiben erhalten. [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
fi

# API-Server-Key generieren
API_SERVER_KEY=$(openssl rand -hex 32)

echo
log "Konfiguration:"
echo "  Domain:       $DOMAIN"
echo "  Email:        $EMAIL"
echo "  Username:     $ADMIN_USER"
echo "  Stack-Dir:    $STACK_DIR"
echo
ask "Mit dieser Konfig fortfahren? [Y/n]"
read -r CONFIRM
[[ "${CONFIRM:-y}" =~ ^[Nn]$ ]] && exit 1

# ============================================================
# 2) System aktualisieren + Basis-Tools installieren
# ============================================================
hr
log "Schritt 2/8: System & Basis-Tools"
hr

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl ufw dnsutils openssl ca-certificates

# ============================================================
# 3) Docker installieren (falls nicht vorhanden)
# ============================================================
hr
log "Schritt 3/8: Docker"
hr

if ! command -v docker &>/dev/null; then
    log "Docker nicht gefunden — installiere offiziell von get.docker.com..."
    curl -fsSL https://get.docker.com | sh
    systemctl enable --now docker
else
    log "Docker schon installiert ($(docker --version))"
fi

if ! docker compose version &>/dev/null; then
    err "docker compose Plugin fehlt — bitte manuell installieren"
    exit 1
fi

# ============================================================
# 4) DNS-Check
# ============================================================
hr
log "Schritt 4/8: DNS-Check"
hr

SERVER_IP=$(curl -sf https://api.ipify.org 2>/dev/null \
    || curl -sf https://icanhazip.com 2>/dev/null \
    || curl -sf https://ifconfig.me 2>/dev/null \
    || echo "")
DOMAIN_IP=$(dig +short "$DOMAIN" A | tail -n1)

log "Server-IP:    ${SERVER_IP:-unbekannt}"
log "Domain zeigt auf: ${DOMAIN_IP:-NICHT GESETZT}"

if [[ -z "$DOMAIN_IP" ]]; then
    warn "Für $DOMAIN ist kein A-Record gesetzt."
    warn "Setz den jetzt bei deinem DNS-Provider: $DOMAIN -> $SERVER_IP"
    ask "Trotzdem weitermachen (Let's Encrypt schlägt fehl, bis DNS stimmt)? [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
elif [[ -n "$SERVER_IP" ]] && [[ "$SERVER_IP" != "$DOMAIN_IP" ]]; then
    warn "Domain zeigt auf $DOMAIN_IP, Server-IP ist $SERVER_IP — passt nicht!"
    ask "Trotzdem fortfahren? [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
else
    log "DNS sieht gut aus ✓"
fi

# ============================================================
# 5) Firewall (UFW)
# ============================================================
hr
log "Schritt 5/8: Firewall"
hr

# Existierende Regeln nicht hart resetten, nur sicher ergänzen
ufw --force default deny incoming >/dev/null
ufw --force default allow outgoing >/dev/null
ufw allow 22/tcp comment 'SSH' >/dev/null
ufw allow 80/tcp comment 'HTTP (Lets Encrypt)' >/dev/null
ufw allow 443/tcp comment 'HTTPS' >/dev/null
ufw --force enable >/dev/null
log "UFW aktiv: SSH + HTTP + HTTPS offen, Rest blockiert"

# ============================================================
# 6) Stack-Dateien schreiben
# ============================================================
hr
log "Schritt 6/8: Stack-Dateien anlegen"
hr

mkdir -p "$STACK_DIR"
cd "$STACK_DIR"
mkdir -p hermes-data caddy-data caddy-config

# Basic-Auth-Hash via Caddy generieren
log "Basic-Auth-Hash generieren..."
AUTH_HASH=$(docker run --rm caddy:2-alpine caddy hash-password --plaintext "$ADMIN_PASS")

# .env
cat > .env <<EOF
API_SERVER_KEY=${API_SERVER_KEY}
EOF
chmod 600 .env

# docker-compose.yml
cat > docker-compose.yml <<EOF
services:
  hermes:
    image: nousresearch/hermes-agent:latest
    container_name: hermes
    restart: unless-stopped
    command: gateway run
    volumes:
      - ./hermes-data:/opt/data
    environment:
      - HERMES_DASHBOARD=1
      - HERMES_DASHBOARD_HOST=0.0.0.0
      - API_SERVER_ENABLED=true
      - API_SERVER_HOST=0.0.0.0
      - API_SERVER_KEY=\${API_SERVER_KEY}
      - API_SERVER_CORS_ORIGINS=https://${DOMAIN}
    networks:
      - hermes-net
    # KEIN ports-Block: Hermes-Ports sind nur intern erreichbar.
    # Caddy übernimmt TLS und Routing.

  caddy:
    image: caddy:2-alpine
    container_name: caddy
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./caddy-data:/data
      - ./caddy-config:/config
    networks:
      - hermes-net

networks:
  hermes-net:
    driver: bridge
EOF

# Caddyfile — der Hash enthält \$-Zeichen, die direkt geschrieben werden
cat > Caddyfile <<EOF
{
    email ${EMAIL}
}

${DOMAIN} {
    encode gzip zstd

    # Hermes-Dashboard hat keine eigene Auth → Basic Auth davor.
    basic_auth {
        ${ADMIN_USER} ${AUTH_HASH}
    }

    reverse_proxy hermes:9119
}
EOF

# Permissions für Hermes-Daten (Container läuft als UID 10000)
chown -R 10000:10000 hermes-data || true

# Permissions für den Stack-Manager:
# Wenn das Script via 'sudo' aufgerufen wurde, übergeben wir die
# Top-Level-Configs an den ursprünglichen User, damit der spaeter
# 'docker compose ...' ohne sudo ausfuehren kann.
# (Daten-Unterverzeichnisse bleiben bei ihren Container-Usern.)
if [[ -n "${SUDO_USER:-}" ]] && [[ "$SUDO_USER" != "root" ]]; then
    log "Top-Level-Configs an User '$SUDO_USER' uebergeben..."
    chown "$SUDO_USER:$SUDO_USER" "$STACK_DIR"
    chown "$SUDO_USER:$SUDO_USER" "$STACK_DIR/.env"
    chown "$SUDO_USER:$SUDO_USER" "$STACK_DIR/docker-compose.yml"
    chown "$SUDO_USER:$SUDO_USER" "$STACK_DIR/Caddyfile"
    # .env behält 600 — nur der User darf den API-Key lesen
fi

log "Dateien geschrieben:"
echo "    ${STACK_DIR}/docker-compose.yml"
echo "    ${STACK_DIR}/Caddyfile"
echo "    ${STACK_DIR}/.env"

# ============================================================
# 7) Hermes initialer Setup-Wizard
# ============================================================
hr
log "Schritt 7/8: Hermes-Setup-Wizard"
hr
echo "Jetzt fragt Hermes nach deinen LLM-API-Keys (Anthropic, OpenAI, ..)."
echo "Du kannst auch leer durchklicken — Keys später in:"
echo "  ${STACK_DIR}/hermes-data/.env"
echo
ask "Setup-Wizard jetzt starten? [Y/n]"
read -r CONFIRM
if [[ ! "${CONFIRM:-y}" =~ ^[Nn]$ ]]; then
    docker run -it --rm \
        -v "${STACK_DIR}/hermes-data":/opt/data \
        nousresearch/hermes-agent setup || warn "Setup übersprungen oder Fehler — kannst du später erneut starten"
else
    log "Setup übersprungen — du kannst es so nachholen:"
    echo "  docker run -it --rm -v ${STACK_DIR}/hermes-data:/opt/data nousresearch/hermes-agent setup"
fi

# Nochmal Permissions, weil Setup als root gelaufen sein könnte
chown -R 10000:10000 hermes-data || true

# ============================================================
# 8) Stack starten
# ============================================================
hr
log "Schritt 8/8: Stack starten"
hr

docker compose pull
docker compose up -d

log "Warte auf Container-Health (15s)..."
sleep 15

echo
log "Container-Status:"
docker compose ps

# ============================================================
# Abschluss
# ============================================================
echo
echo "============================================================"
echo "  ✅  Hermes ist installiert!"
echo "============================================================"
echo
echo "  🌐 Dashboard:   https://${DOMAIN}"
echo "  👤 Username:    ${ADMIN_USER}"
if [[ "$GENERATED_PASS" -eq 1 ]]; then
echo "  🔑 Passwort:    ${ADMIN_PASS}    ← BITTE JETZT NOTIEREN!"
else
echo "  🔑 Passwort:    (das eingegebene)"
fi
echo
echo "  📁 Stack-Dir:   ${STACK_DIR}"
echo "  📦 Daten:       ${STACK_DIR}/hermes-data  ← regelmäßig backuppen!"
echo
echo "------------------------------------------------------------"
echo "  Nützliche Kommandos:"
echo "------------------------------------------------------------"
echo "    cd ${STACK_DIR}"
echo "    docker compose logs -f          # alle Logs"
echo "    docker compose logs -f caddy    # nur Caddy (TLS-Probleme)"
echo "    docker compose logs -f hermes   # nur Hermes"
echo "    docker compose restart"
echo "    docker compose down             # Stack stoppen"
echo "    docker compose pull && docker compose up -d   # Update"
echo
echo "  Hermes-CLI im laufenden Container:"
echo "    docker exec -it hermes /opt/hermes/.venv/bin/hermes"
echo
echo "------------------------------------------------------------"
warn "Let's Encrypt braucht ~30-60s für das erste Zertifikat."
warn "Falls https://${DOMAIN} nicht direkt geht:"
echo "    docker compose logs caddy | tail -30"
echo
