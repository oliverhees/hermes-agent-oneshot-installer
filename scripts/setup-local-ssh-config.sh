#!/usr/bin/env bash
# ============================================================
#  setup-local-ssh-config.sh   (Phase 1b)
#
#  LOKAL auf DEINEM Rechner (Mac/Linux), NICHT auf dem Server!
#
#  Schreibt einen SSH-Config-Eintrag in ~/.ssh/config, damit
#  du den Server kuenftig mit `ssh hermes` ansprechen kannst.
#
#  Voraussetzung: setup-local-ssh-keygen.sh wurde ausgefuehrt
#  UND der Server ist bei Hetzner bestellt (Server-IP liegt vor).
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
  ║      Phase 1b: SSH-Config schreiben (LOKAL)           ║
  ║   Macht `ssh hermes` moeglich, ohne Key/User/Port     ║
  ╚═══════════════════════════════════════════════════════╝
BANNER
echo

# --- OS erkennen ---------------------------------------
IS_MACOS=0
[[ "$(uname -s)" == "Darwin" ]] && IS_MACOS=1

# --- ~/.ssh/config vorbereiten -------------------------
SSH_DIR="$HOME/.ssh"
SSH_CONFIG="$SSH_DIR/config"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
touch "$SSH_CONFIG"
chmod 600 "$SSH_CONFIG"

# --- Existierende Keys finden --------------------------
# Sucht JEDE Datei in ~/.ssh/, die ein passendes .pub-Pendant hat
# (egal wie sie heisst - hermes_ed25519, mein_key, id_rsa, ...)
mapfile -t AVAILABLE_KEYS < <(
    for f in "$SSH_DIR"/*; do
        [[ -f "$f" ]] || continue
        [[ "$f" =~ \.pub$ ]] && continue
        [[ -f "$f.pub" ]] || continue
        echo "$f"
    done | sort
)

if [[ ${#AVAILABLE_KEYS[@]} -eq 0 ]]; then
    err "Keine SSH-Keys in $SSH_DIR/ gefunden."
    err "(= keine Datei mit passendem .pub-Pendant)"
    err "Bitte erst Phase 1 ausfuehren: bash setup-local-ssh-keygen.sh"
    exit 1
fi

# ============================================================
# Eingaben
# ============================================================
hr
log "Konfiguration"
hr

# Key-Auswahl
log "Gefundene SSH-Keys in $SSH_DIR/ (Dateien mit .pub-Pendant):"
for i in "${!AVAILABLE_KEYS[@]}"; do
    KEY_FILE="${AVAILABLE_KEYS[$i]}"
    SIZE=$(wc -c <"$KEY_FILE" | tr -d ' ')
    # Mac (BSD) und Linux (GNU) haben unterschiedliches date/stat
    if MOD=$(date -r "$KEY_FILE" '+%Y-%m-%d %H:%M' 2>/dev/null); then :
    else MOD=$(stat -c '%y' "$KEY_FILE" 2>/dev/null | cut -d. -f1)
    fi
    echo "  $((i+1))) $(basename "$KEY_FILE")    (${SIZE}B, ${MOD})"
done
echo "  c) Eigenen Pfad eintragen"
echo

ask "Welcher Key? [1]:"
read -r KEY_CHOICE
KEY_CHOICE=${KEY_CHOICE:-1}

if [[ "$KEY_CHOICE" =~ ^[cC]$ ]]; then
    ask "Pfad zur Private-Key-Datei (z.B. ~/.ssh/mein_key):"
    read -r CUSTOM_PATH
    # ~ expandieren
    CUSTOM_PATH="${CUSTOM_PATH/#\~/$HOME}"
    if [[ ! -f "$CUSTOM_PATH" ]]; then
        err "Datei nicht gefunden: $CUSTOM_PATH"
        exit 1
    fi
    if [[ ! -f "$CUSTOM_PATH.pub" ]]; then
        warn "Achtung: kein passender .pub gefunden fuer $CUSTOM_PATH"
        ask "Trotzdem benutzen? [y/N]"
        read -r CONFIRM
        [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
    fi
    KEY_PATH="$CUSTOM_PATH"
elif [[ "$KEY_CHOICE" =~ ^[0-9]+$ ]] \
    && [[ "$KEY_CHOICE" -ge 1 ]] \
    && [[ "$KEY_CHOICE" -le ${#AVAILABLE_KEYS[@]} ]]; then
    KEY_PATH="${AVAILABLE_KEYS[$((KEY_CHOICE-1))]}"
else
    err "Ungueltige Auswahl"
    exit 1
fi
log "Gewaehlt: $KEY_PATH"

# Alias
ask "Alias fuer die SSH-Config [hermes]:"
read -r ALIAS
ALIAS=${ALIAS:-hermes}

if ! [[ "$ALIAS" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    err "Alias enthaelt ungueltige Zeichen"
    exit 1
fi

# Existiert der Alias schon?
OVERWRITE_CONFIG=0
if grep -qE "^[[:space:]]*Host[[:space:]]+${ALIAS}([[:space:]]|$)" "$SSH_CONFIG"; then
    warn "Host '$ALIAS' existiert schon in $SSH_CONFIG"
    ask "Eintrag ueberschreiben? [y/N]"
    read -r CONFIRM
    [[ "${CONFIRM:-n}" =~ ^[Yy]$ ]] || exit 1
    OVERWRITE_CONFIG=1
fi

# Server-IP (PFLICHT)
while true; do
    ask "Server-IP oder Hostname (aus Hetzner Dashboard):"
    read -r SERVER_HOST
    if [[ -z "$SERVER_HOST" ]]; then
        err "Server-IP darf nicht leer sein"
        continue
    fi
    if [[ "$SERVER_HOST" == "PASTE-SERVER-IP-HIER" ]] || [[ "$SERVER_HOST" == "x.x.x.x" ]]; then
        err "Bitte echte Server-IP eingeben, kein Platzhalter"
        continue
    fi
    break
done

ask "SSH-User auf dem Server [admin]:"
read -r SSH_USER
SSH_USER=${SSH_USER:-admin}

ask "SSH-Port [22]:"
read -r SSH_PORT
SSH_PORT=${SSH_PORT:-22}
if ! [[ "$SSH_PORT" =~ ^[0-9]+$ ]] || [[ "$SSH_PORT" -lt 1 ]] || [[ "$SSH_PORT" -gt 65535 ]]; then
    err "SSH-Port ungueltig"
    exit 1
fi

# ============================================================
# Alten Block entfernen (falls Overwrite)
# ============================================================
if [[ "$OVERWRITE_CONFIG" -eq 1 ]]; then
    log "Alten Host-Block entfernen..."
    cp "$SSH_CONFIG" "$SSH_CONFIG.backup.$(date +%Y%m%d-%H%M%S)"
    log "Backup: $SSH_CONFIG.backup.*"

    python3 - <<PYEOF
import pathlib
p = pathlib.Path("$SSH_CONFIG")
lines = p.read_text().splitlines()
out = []
removing = False
for line in lines:
    if line.startswith("Host ") or line.startswith("Host\t"):
        names = line.split()[1:]
        if "${ALIAS}" in names:
            removing = True
            continue
        removing = False
        out.append(line)
        continue
    if line.startswith("Match ") or line.startswith("Match\t"):
        removing = False
        out.append(line)
        continue
    if removing:
        if line.startswith((" ", "\t")):
            continue
        if line.strip() == "":
            removing = False
            continue
        removing = False
    out.append(line)
while out and out[-1].strip() == "":
    out.pop()
p.write_text("\n".join(out) + "\n")
PYEOF
fi

# ============================================================
# Neuen Eintrag anhaengen
# ============================================================
hr
log "Eintrag in $SSH_CONFIG schreiben"
hr

{
    echo ""
    echo "# Hermes-Server — angelegt $(date +%Y-%m-%d)"
    echo "Host $ALIAS"
    echo "    HostName $SERVER_HOST"
    echo "    User $SSH_USER"
    echo "    Port $SSH_PORT"
    echo "    IdentityFile $KEY_PATH"
    echo "    IdentitiesOnly yes"
    echo "    AddKeysToAgent yes"
    if [[ "$IS_MACOS" -eq 1 ]]; then
        echo "    UseKeychain yes"
    fi
    echo "    ServerAliveInterval 60"
    echo "    ServerAliveCountMax 3"
} >> "$SSH_CONFIG"

chmod 600 "$SSH_CONFIG"
log "Eintrag geschrieben ✓"

# ============================================================
# Key in ssh-agent laden
# ============================================================
if command -v ssh-add &>/dev/null; then
    log "Key in ssh-agent laden..."
    if [[ "$IS_MACOS" -eq 1 ]]; then
        ssh-add --apple-use-keychain "$KEY_PATH" 2>/dev/null \
            || ssh-add "$KEY_PATH" 2>/dev/null || true
    else
        ssh-add "$KEY_PATH" 2>/dev/null || true
    fi
fi

# ============================================================
# Output
# ============================================================
echo
echo "============================================================"
echo -e "${GREEN}  ✅  SSH-Config fertig${NC}"
echo "============================================================"
echo
echo "  Server:  $SERVER_HOST"
echo "  Alias:   $ALIAS"
echo "  User:    $SSH_USER"
echo "  Key:     $KEY_PATH"
echo
echo "------------------------------------------------------------"
echo "  📡 Verbinden:"
echo "------------------------------------------------------------"
echo
echo -e "    ${CYAN}ssh root@$ALIAS${NC}             # INITIAL fuers Hardening"
echo -e "    ${CYAN}ssh $ALIAS${NC}                  # SPAETER, als '$SSH_USER'"
echo
echo "  (Beim ERSTEN Login wird Hetzner nach 'fingerprint' fragen → mit 'yes' bestaetigen)"
echo
echo "------------------------------------------------------------"
echo "  ⏭️  Nächste Schritte:"
echo "------------------------------------------------------------"
echo
echo "  1. Erstmal als root einloggen + Hardening laufen lassen:"
echo "       scp harden-server.sh root@$ALIAS:/root/"
echo "       ssh root@$ALIAS"
echo "       bash harden-server.sh"
echo
echo "  2. Nach Hardening: als admin weiterarbeiten:"
echo "       ssh $ALIAS"
echo
echo "  3. DNS + Hermes installieren → siehe DEPLOYMENT.md Phase 5+6"
echo
