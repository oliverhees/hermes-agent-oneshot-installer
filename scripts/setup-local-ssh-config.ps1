# =============================================================
#  setup-local-ssh-config.ps1   (Phase 1b)
#
#  LOKAL auf DEINEM Windows-Rechner, NICHT auf dem Server!
#
#  Schreibt einen SSH-Config-Eintrag in $env:USERPROFILE\.ssh\config
#  damit du den Server kuenftig mit `ssh hermes` ansprechen kannst.
#
#  Voraussetzung: setup-local-ssh-keygen.ps1 wurde ausgefuehrt
#  UND der Server ist bei Hetzner bestellt (Server-IP liegt vor).
#
#  Aufruf:
#   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#   .\setup-local-ssh-config.ps1
# =============================================================

#Requires -Version 5.1

function Write-Info  { param($Msg) Write-Host "[INFO]  $Msg" -ForegroundColor Green }
function Write-Warn  { param($Msg) Write-Host "[WARN]  $Msg" -ForegroundColor Yellow }
function Write-Err   { param($Msg) Write-Host "[ERR ]  $Msg" -ForegroundColor Red }
function Write-Ask   { param($Msg) Write-Host "[?   ]  $Msg" -ForegroundColor Cyan }
function Write-Hr    { Write-Host "------------------------------------------------------------" }

Clear-Host
@'
  +=======================================================+
  |      Phase 1b: SSH-Config schreiben (LOKAL)           |
  |   Macht `ssh hermes` moeglich, ohne Key/User/Port     |
  +=======================================================+
'@ | Write-Host -ForegroundColor Cyan
Write-Host ""

# --- ~/.ssh/config vorbereiten -------------------------
$SshDir = Join-Path $env:USERPROFILE ".ssh"
$SshConfig = Join-Path $SshDir "config"

if (-not (Test-Path $SshDir)) {
    New-Item -ItemType Directory -Path $SshDir -Force | Out-Null
}
if (-not (Test-Path $SshConfig)) {
    New-Item -ItemType File -Path $SshConfig -Force | Out-Null
}

# --- Existierende Keys finden --------------------------
# Jede Datei in .ssh/, die ein passendes .pub-Pendant hat
# (egal wie sie heisst - hermes_ed25519, mein_key, id_rsa, ...)
$AvailableKeys = Get-ChildItem -Path $SshDir -File |
    Where-Object {
        $_.Extension -ne ".pub" -and
        (Test-Path (Join-Path $_.DirectoryName ($_.Name + ".pub")))
    } |
    Sort-Object Name

if ($AvailableKeys.Count -eq 0) {
    Write-Err "Keine SSH-Keys in $SshDir gefunden."
    Write-Err "(= keine Datei mit passendem .pub-Pendant)"
    Write-Err "Bitte erst Phase 1 ausfuehren: .\setup-local-ssh-keygen.ps1"
    exit 1
}

# =============================================================
# Eingaben
# =============================================================
Write-Hr
Write-Info "Konfiguration"
Write-Hr

# Key-Auswahl
Write-Info "Gefundene SSH-Keys in $SshDir/ (Dateien mit .pub-Pendant):"
for ($i = 0; $i -lt $AvailableKeys.Count; $i++) {
    $k = $AvailableKeys[$i]
    $sizeKb = [math]::Round($k.Length / 1024, 2)
    $date = $k.LastWriteTime.ToString("yyyy-MM-dd HH:mm")
    Write-Host "  $($i + 1)) $($k.Name)    ($sizeKb KB, $date)"
}
Write-Host "  c) Eigenen Pfad eintragen"
Write-Host ""

Write-Ask "Welcher Key? [1]:"
$keyChoice = Read-Host
if ([string]::IsNullOrWhiteSpace($keyChoice)) { $keyChoice = "1" }

if ($keyChoice -match '^[cC]$') {
    Write-Ask "Pfad zur Private-Key-Datei:"
    $customPath = Read-Host
    # ~ expandieren
    if ($customPath -like "~*") {
        $customPath = $customPath -replace '^~', $env:USERPROFILE
    }
    if (-not (Test-Path $customPath)) {
        Write-Err "Datei nicht gefunden: $customPath"
        exit 1
    }
    if (-not (Test-Path "$customPath.pub")) {
        Write-Warn "Achtung: kein passender .pub gefunden fuer $customPath"
        Write-Ask "Trotzdem benutzen? [y/N]"
        $confirm = Read-Host
        if ($confirm -notmatch '^[Yy]') { exit 1 }
    }
    $KeyPath = (Get-Item $customPath).FullName
}
elseif ($keyChoice -match '^\d+$' -and
        [int]$keyChoice -ge 1 -and
        [int]$keyChoice -le $AvailableKeys.Count) {
    $KeyPath = $AvailableKeys[[int]$keyChoice - 1].FullName
}
else {
    Write-Err "Ungueltige Auswahl"
    exit 1
}
Write-Info "Gewaehlt: $KeyPath"

# Alias
Write-Ask "Alias fuer die SSH-Config [hermes]:"
$Alias = Read-Host
if ([string]::IsNullOrWhiteSpace($Alias)) { $Alias = "hermes" }
if ($Alias -notmatch '^[a-zA-Z0-9._-]+$') {
    Write-Err "Alias enthaelt ungueltige Zeichen"
    exit 1
}

# Existiert schon?
$configText = Get-Content $SshConfig -Raw -ErrorAction SilentlyContinue
if ([string]::IsNullOrEmpty($configText)) { $configText = "" }

$OverwriteConfig = $false
if ($configText -match "(?m)^\s*Host\s+$([regex]::Escape($Alias))(\s|$)") {
    Write-Warn "Host '$Alias' existiert schon in $SshConfig"
    Write-Ask "Eintrag ueberschreiben? [y/N]"
    $confirm = Read-Host
    if ($confirm -notmatch '^[Yy]') { exit 1 }
    $OverwriteConfig = $true
}

# Server-IP (Pflicht)
while ($true) {
    Write-Ask "Server-IP oder Hostname (aus Hetzner Dashboard):"
    $ServerHost = Read-Host
    if ([string]::IsNullOrWhiteSpace($ServerHost)) {
        Write-Err "Server-IP darf nicht leer sein"
        continue
    }
    if ($ServerHost -eq "PASTE-SERVER-IP-HIER" -or $ServerHost -eq "x.x.x.x") {
        Write-Err "Bitte echte Server-IP eingeben, kein Platzhalter"
        continue
    }
    break
}

Write-Ask "SSH-User auf dem Server [admin]:"
$SshUser = Read-Host
if ([string]::IsNullOrWhiteSpace($SshUser)) { $SshUser = "admin" }

Write-Ask "SSH-Port [22]:"
$SshPortInput = Read-Host
if ([string]::IsNullOrWhiteSpace($SshPortInput)) { $SshPort = 22 }
else {
    if ($SshPortInput -notmatch '^\d+$' -or [int]$SshPortInput -lt 1 -or [int]$SshPortInput -gt 65535) {
        Write-Err "SSH-Port ungueltig"
        exit 1
    }
    $SshPort = [int]$SshPortInput
}

# =============================================================
# Alten Block entfernen (falls Overwrite)
# =============================================================
if ($OverwriteConfig) {
    Write-Info "Alten Host-Block entfernen..."
    $backup = "$SshConfig.backup.$(Get-Date -Format yyyyMMdd-HHmmss)"
    Copy-Item $SshConfig $backup
    Write-Info "Backup: $backup"

    $lines = Get-Content $SshConfig
    $out = New-Object System.Collections.ArrayList
    $removing = $false

    foreach ($line in $lines) {
        if ($line -match '^Host[\s\t]+(.+)$') {
            $hostNames = $Matches[1].Trim() -split '\s+'
            if ($hostNames -contains $Alias) {
                $removing = $true
                continue
            }
            $removing = $false
            [void]$out.Add($line)
            continue
        }
        if ($line -match '^Match[\s\t]') {
            $removing = $false
            [void]$out.Add($line)
            continue
        }
        if ($removing) {
            if ($line -match '^[\s\t]') { continue }
            if ([string]::IsNullOrWhiteSpace($line)) {
                $removing = $false
                continue
            }
            $removing = $false
        }
        [void]$out.Add($line)
    }
    while ($out.Count -gt 0 -and [string]::IsNullOrWhiteSpace($out[$out.Count - 1])) {
        $out.RemoveAt($out.Count - 1)
    }
    $out | Set-Content $SshConfig -Encoding UTF8
}

# =============================================================
# Neuen Eintrag anhaengen
# =============================================================
Write-Hr
Write-Info "Eintrag in $SshConfig schreiben"
Write-Hr

# Pfad mit forward-slashes fuer SSH-Config
$KeyPathForConfig = $KeyPath -replace '\\', '/'

$entry = @"

# Hermes-Server - angelegt $(Get-Date -Format yyyy-MM-dd)
Host $Alias
    HostName $ServerHost
    User $SshUser
    Port $SshPort
    IdentityFile $KeyPathForConfig
    IdentitiesOnly yes
    AddKeysToAgent yes
    ServerAliveInterval 60
    ServerAliveCountMax 3
"@

Add-Content -Path $SshConfig -Value $entry -Encoding UTF8

# ACL: nur aktueller User
try {
    $acl = Get-Acl $SshConfig
    $acl.SetAccessRuleProtection($true, $false)
    $acl.Access | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $env:USERNAME, "FullControl", "Allow"
    )
    $acl.SetAccessRule($rule)
    Set-Acl $SshConfig $acl
} catch {
    Write-Warn "ACL konnte nicht gesetzt werden: $_"
}

Write-Info "Eintrag geschrieben OK"

# =============================================================
# Key in ssh-agent laden
# =============================================================
$sshAgent = Get-Service ssh-agent -ErrorAction SilentlyContinue
if ($sshAgent -and $sshAgent.Status -eq 'Running') {
    Write-Info "Key in ssh-agent laden..."
    & ssh-add $KeyPath 2>$null | Out-Null
} elseif ($sshAgent) {
    Write-Warn "ssh-agent ist installiert aber nicht gestartet."
    Write-Warn "Starten (einmalig als Admin):"
    Write-Warn "  Set-Service ssh-agent -StartupType Automatic; Start-Service ssh-agent"
}

# =============================================================
# Output
# =============================================================
Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  SSH-Config fertig" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  Server:  $ServerHost"
Write-Host "  Alias:   $Alias"
Write-Host "  User:    $SshUser"
Write-Host "  Key:     $KeyPath"
Write-Host ""
Write-Host "------------------------------------------------------------"
Write-Host "  Verbinden:"
Write-Host "------------------------------------------------------------"
Write-Host ""
Write-Host "    ssh root@$Alias             # INITIAL fuers Hardening" -ForegroundColor Cyan
Write-Host "    ssh $Alias                  # SPAETER, als '$SshUser'" -ForegroundColor Cyan
Write-Host ""
Write-Host "  (Beim ERSTEN Login wird Hetzner nach 'fingerprint' fragen -> mit 'yes' bestaetigen)"
Write-Host ""
Write-Host "------------------------------------------------------------"
Write-Host "  Naechste Schritte:"
Write-Host "------------------------------------------------------------"
Write-Host ""
Write-Host "  1. Erstmal als root einloggen + Hardening laufen lassen:"
Write-Host "       scp harden-server.sh root@${Alias}:/root/"
Write-Host "       ssh root@$Alias"
Write-Host "       bash harden-server.sh"
Write-Host ""
Write-Host "  2. Nach Hardening: als admin weiterarbeiten:"
Write-Host "       ssh $Alias"
Write-Host ""
Write-Host "  3. DNS + Hermes installieren -> siehe DEPLOYMENT.md Phase 5+6"
Write-Host ""
