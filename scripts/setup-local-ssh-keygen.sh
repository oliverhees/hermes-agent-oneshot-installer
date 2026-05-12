#!/usr/bin/env bash
# ============================================================
#  setup-local-ssh-keygen.sh   (Phase 1a)
#
#  LOKAL auf DEINEM Rechner (Mac/Linux), NICHT auf dem Server!
#
#  Erzeugt einen eigenen ed25519-SSH-Key fuer diesen Server
#  und zeigt den Public-Key zum Pasten in die Hetzner Console.
#
#  Was DANACH passiert:
#   1. Pubkey in Hetzner Console -> Security -> SSH Keys einfuegen
#   2. Server bestellen (Hetzner gibt dir eine IP)
#   3. setup-local-ssh-config.sh ausfuehren, IP eintragen
# ============================================================

set -euo pipefail

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'
log()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()  { echo -e "${RED}[ERR ]${NC}  $*" >&2; }
ask()  { echo -e "${BLUE}[?   ]${NC}  $*"; }
hr()   { echo "------------------------------------------------------------"; }

clear
cat <<'BANNER'
  ╔═══════════════════════════════════════════════════════╗
  ║      Phase 1a: SSH-Key generieren (LOKAL)             ║
  ║   Erzeugt eigenen Key + zeigt Pubkey fuer Hetzner     ║
  ╚═══════════════════════════════════════════════════════╝
BANNER
echo

# --- Sicherheit: nicht versehentlich auf dem Server -----
if [[ -f /etc/hetzner-build || -d /etc/hetzner ]]; then
    warn "Sieht so aus als waerst du auf einem Hetzner-Server."
    warn "Das Script gehoert LOKAL auf deinen Rechner!"
    ask "Trotzdem fortfahren? [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
fi

if ! command -v ssh-keygen &>/dev/null; then
    err "ssh-keygen nicht gefunden — bitte OpenSSH installieren"
    exit 1
fi

# --- ~/.ssh vorbereiten ---------------------------------
SSH_DIR="$HOME/.ssh"
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

# ============================================================
# Eingaben
# ============================================================
hr
log "Key-Konfiguration"
hr

ask "Key-Dateiname (in ~/.ssh/) [hermes_ed25519]:"
read -r KEY_NAME
KEY_NAME=${KEY_NAME:-hermes_ed25519}
KEY_PATH="$SSH_DIR/$KEY_NAME"

if [[ -f "$KEY_PATH" ]]; then
    warn "Key '$KEY_PATH' existiert schon!"
    ask "Neu generieren und ueberschreiben? [y/N]"
    read -r CONFIRM
    if [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]]; then
        rm -f "$KEY_PATH" "$KEY_PATH.pub"
    else
        log "Bestehenden Key behalten — Pubkey nochmal anzeigen:"
        echo
        cat "$KEY_PATH.pub"
        echo
        log "Naechster Schritt: Pubkey oben in Hetzner Console pasten, Server bestellen,"
        log "dann setup-local-ssh-config.sh ausfuehren."
        exit 0
    fi
fi

ask "Email/Comment fuer den Key [$(whoami)@$(hostname)]:"
read -r KEY_COMMENT
KEY_COMMENT=${KEY_COMMENT:-"$(whoami)@$(hostname)"}

ask "Passphrase setzen? (empfohlen) [Y/n]"
read -r USE_PASSPHRASE
if [[ "${USE_PASSPHRASE:-y}" =~ ^[Nn]$ ]]; then
    NO_PASSPHRASE=1
else
    NO_PASSPHRASE=0
fi

# ============================================================
# Key generieren
# ============================================================
hr
log "Generiere ed25519-Keypair: $KEY_PATH"
hr

if [[ "$NO_PASSPHRASE" -eq 1 ]]; then
    ssh-keygen -t ed25519 -C "$KEY_COMMENT" -f "$KEY_PATH" -N ""
else
    ssh-keygen -t ed25519 -C "$KEY_COMMENT" -f "$KEY_PATH"
fi

chmod 600 "$KEY_PATH"
chmod 644 "$KEY_PATH.pub"

# ============================================================
# Output
# ============================================================
echo
echo "============================================================"
echo -e "${GREEN}  ✅  Key generiert${NC}"
echo "============================================================"
echo
echo -e "${CYAN}Dein Public Key (fuer Hetzner Console):${NC}"
echo
cat "$KEY_PATH.pub"
echo
echo "------------------------------------------------------------"
echo "  📋 Was du JETZT machst:"
echo "------------------------------------------------------------"
echo
echo "  1. Pubkey oben markieren + kopieren"
echo
echo "  2. https://console.hetzner.cloud im Browser oeffnen"
echo "       → Security → SSH Keys → Add SSH Key"
echo "       → Pubkey einfuegen, Namen geben"
echo
echo "  3. Server bestellen:"
echo "       → Servers → Add Server"
echo "       → Ubuntu 24.04, mindestens CX22 (4 GB RAM)"
echo "       → Bei 'SSH Keys' deinen Key anhaken"
echo "       → Create & Buy"
echo
echo "  4. Server-IP aus dem Hetzner-Dashboard notieren"
echo
echo "  5. ZURUECK zu diesem Terminal kommen und ausfuehren:"
echo
echo -e "       ${CYAN}bash setup-local-ssh-config.sh${NC}"
echo
echo "       Da wirst du nach der Server-IP gefragt + der Rest"
echo "       der SSH-Config wird geschrieben."
echo
echo "------------------------------------------------------------"
echo "  🔑 Key-Dateien:"
echo "------------------------------------------------------------"
echo
echo "    Private:  $KEY_PATH"
echo "    Public:   $KEY_PATH.pub"
echo
warn "Den PRIVATE Key NIE weitergeben — nur den .pub teilen."
echo
