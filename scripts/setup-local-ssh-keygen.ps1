# =============================================================
#  setup-local-ssh-keygen.ps1   (Phase 1a)
#
#  LOKAL auf DEINEM Windows-Rechner, NICHT auf dem Server!
#
#  Erzeugt einen eigenen ed25519-SSH-Key fuer diesen Server
#  und zeigt den Public-Key zum Pasten in die Hetzner Console.
#
#  Was DANACH passiert:
#   1. Pubkey in Hetzner Console -> Security -> SSH Keys einfuegen
#   2. Server bestellen (Hetzner gibt dir eine IP)
#   3. setup-local-ssh-config.ps1 ausfuehren, IP eintragen
#
#  Aufruf:
#   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#   .\setup-local-ssh-keygen.ps1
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
  |      Phase 1a: SSH-Key generieren (LOKAL)             |
  |   Erzeugt eigenen Key + zeigt Pubkey fuer Hetzner     |
  +=======================================================+
'@ | Write-Host -ForegroundColor Cyan
Write-Host ""

# --- ssh-keygen-Check ----------------------------------
if (-not (Get-Command ssh-keygen -ErrorAction SilentlyContinue)) {
    Write-Err "ssh-keygen nicht gefunden."
    Write-Err "OpenSSH-Client installieren:"
    Write-Err "  Settings -> Apps -> Optional Features -> OpenSSH Client"
    Write-Err "Oder in PowerShell als Admin:"
    Write-Err "  Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0"
    exit 1
}

# --- ~/.ssh vorbereiten --------------------------------
$SshDir = Join-Path $env:USERPROFILE ".ssh"
if (-not (Test-Path $SshDir)) {
    New-Item -ItemType Directory -Path $SshDir -Force | Out-Null
    Write-Info "Verzeichnis angelegt: $SshDir"
}

# =============================================================
# Eingaben
# =============================================================
Write-Hr
Write-Info "Key-Konfiguration"
Write-Hr

Write-Ask "Key-Dateiname (in $SshDir) [hermes_ed25519]:"
$KeyName = Read-Host
if ([string]::IsNullOrWhiteSpace($KeyName)) { $KeyName = "hermes_ed25519" }
$KeyPath = Join-Path $SshDir $KeyName

if (Test-Path $KeyPath) {
    Write-Warn "Key '$KeyPath' existiert schon!"
    Write-Ask "Neu generieren und ueberschreiben? [y/N]"
    $confirm = Read-Host
    if ($confirm -match '^[Yy]') {
        Remove-Item $KeyPath -Force -ErrorAction SilentlyContinue
        Remove-Item "$KeyPath.pub" -Force -ErrorAction SilentlyContinue
    } else {
        Write-Info "Bestehenden Key behalten - Pubkey nochmal anzeigen:"
        Write-Host ""
        Get-Content "$KeyPath.pub"
        Write-Host ""
        Write-Info "Naechster Schritt: Pubkey oben in Hetzner Console pasten,"
        Write-Info "Server bestellen, dann setup-local-ssh-config.ps1 ausfuehren."
        exit 0
    }
}

Write-Ask "Email/Comment fuer den Key [$env:USERNAME@$env:COMPUTERNAME]:"
$KeyComment = Read-Host
if ([string]::IsNullOrWhiteSpace($KeyComment)) {
    $KeyComment = "$env:USERNAME@$env:COMPUTERNAME"
}

Write-Ask "Passphrase setzen? (empfohlen) [Y/n]"
$passphraseChoice = Read-Host
$NoPassphrase = ($passphraseChoice -match '^[Nn]')

# =============================================================
# Key generieren
# =============================================================
Write-Hr
Write-Info "Generiere ed25519-Keypair: $KeyPath"
Write-Hr

if ($NoPassphrase) {
    & ssh-keygen -t ed25519 -C $KeyComment -f $KeyPath -N '""'
} else {
    & ssh-keygen -t ed25519 -C $KeyComment -f $KeyPath
}

if (-not (Test-Path $KeyPath)) {
    Write-Err "Key-Generierung fehlgeschlagen"
    exit 1
}

# ACL: nur aktueller User
try {
    $acl = Get-Acl $KeyPath
    $acl.SetAccessRuleProtection($true, $false)
    $acl.Access | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $env:USERNAME, "FullControl", "Allow"
    )
    $acl.SetAccessRule($rule)
    Set-Acl $KeyPath $acl
} catch {
    Write-Warn "ACL konnte nicht gesetzt werden: $_"
}

# =============================================================
# Output
# =============================================================
Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  Key generiert" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Dein Public Key (fuer Hetzner Console):" -ForegroundColor Cyan
Write-Host ""
Get-Content "$KeyPath.pub"
Write-Host ""
Write-Host "------------------------------------------------------------"
Write-Host "  Was du JETZT machst:"
Write-Host "------------------------------------------------------------"
Write-Host ""
Write-Host "  1. Pubkey oben markieren + kopieren (Rechtsklick = Copy)"
Write-Host ""
Write-Host "  2. https://console.hetzner.cloud im Browser oeffnen"
Write-Host "       -> Security -> SSH Keys -> Add SSH Key"
Write-Host "       -> Pubkey einfuegen, Namen geben"
Write-Host ""
Write-Host "  3. Server bestellen:"
Write-Host "       -> Servers -> Add Server"
Write-Host "       -> Ubuntu 24.04, mindestens CX22 (4 GB RAM)"
Write-Host "       -> Bei 'SSH Keys' deinen Key anhaken"
Write-Host "       -> Create & Buy"
Write-Host ""
Write-Host "  4. Server-IP aus dem Hetzner-Dashboard notieren"
Write-Host ""
Write-Host "  5. ZURUECK zu PowerShell und ausfuehren:"
Write-Host ""
Write-Host "       .\setup-local-ssh-config.ps1" -ForegroundColor Cyan
Write-Host ""
Write-Host "       Da wirst du nach der Server-IP gefragt + der Rest"
Write-Host "       der SSH-Config wird geschrieben."
Write-Host ""
Write-Host "------------------------------------------------------------"
Write-Host "  Key-Dateien:"
Write-Host "------------------------------------------------------------"
Write-Host ""
Write-Host "    Private:  $KeyPath"
Write-Host "    Public:   $KeyPath.pub"
Write-Host ""
Write-Warn "Den PRIVATE Key NIE weitergeben - nur den .pub teilen."
Write-Host ""
