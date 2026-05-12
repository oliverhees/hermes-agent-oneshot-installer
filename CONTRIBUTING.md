# Contributing

Thanks for your interest in improving this installer! This project is a community resource — improvements that help others are very welcome.

## Quick Start

1. Fork the repo
2. Create a feature branch: `git checkout -b feature/my-improvement`
3. Make your changes (see guidelines below)
4. Test on a real Hetzner box if your change affects the install flow
5. Submit a PR with a clear description of what + why

## What's a Good Contribution

- **Fixes for breakage** when the upstream Hermes Agent image changes
- **New optional layers** (Authelia/Authentik scripts, backup automation, monitoring)
- **Better docs** — especially troubleshooting entries based on real problems you ran into
- **Platform support** — Windows/macOS/Linux compatibility improvements
- **Other VPS providers** — adapt for Netcup, DigitalOcean, OVH, etc.

## What to Avoid

- Adding telemetry, analytics, or anything that phones home
- Breaking changes to existing script flags or env-vars without a migration path
- Adding heavy dependencies (the install should still run on a fresh Ubuntu box in under 2 minutes)
- Hardcoding personal/private domains, IPs, or credentials

## Code Style

**Bash:**
- `set -euo pipefail` at the top
- Shellcheck-clean (run `shellcheck scripts/*.sh` before submitting)
- 4-space indentation
- All user-facing strings use the existing color helpers (`log`, `warn`, `err`, `ask`)

**PowerShell:**
- `#Requires -Version 5.1` at the top
- PSScriptAnalyzer-clean (excluding `PSAvoidUsingWriteHost` and `PSUseBOMForUnicodeEncodedFile`)
- ASCII-only (no umlauts in the script itself — write `ue` instead of `ü`)
- Same color helper pattern (`Write-Info`, `Write-Warn`, etc.)

**Markdown:**
- Both `README.md` (English) and `README.de.md` (German) stay in sync for major changes
- Both `docs/DEPLOYMENT.en.md` and `docs/DEPLOYMENT.de.md` stay in sync

## Testing Your Changes

Before submitting:

```bash
# Bash syntax + lint
bash -n scripts/*.sh
shellcheck scripts/*.sh

# PowerShell syntax check (requires pwsh installed)
pwsh -Command "foreach (\$f in @('scripts/setup-local-ssh-keygen.ps1','scripts/setup-local-ssh-config.ps1')) {
    \$errors = \$null
    [System.Management.Automation.Language.Parser]::ParseFile(\$f, [ref]\$null, [ref]\$errors) | Out-Null
    if (\$errors.Count -gt 0) { \$errors | ForEach-Object { Write-Host \$_.Message } }
}"
```

End-to-end test on a real Hetzner box is highly recommended for anything that touches the install flow.

## Reporting Issues

When opening an issue:

1. **OS / version** — Ubuntu 22.04 / 24.04 / Debian 12 / etc.
2. **VPS provider** — Hetzner Cloud / Hetzner Robot / other
3. **What you ran** — exact command
4. **What you expected** — and what happened instead
5. **Relevant logs** — paste the last 30 lines of `docker compose logs caddy` or the script's terminal output

Redact your real domain, IPs, and any secrets before pasting.

## License

By submitting a PR, you agree your contributions will be licensed under the MIT License (see `LICENSE`).

## Author

Oliver Hees ([Aiianer](https://aiianer.de))

- **Skool Community:** [skool.com/aiianer](https://skool.com/aiianer)
- **YouTube:** [youtube.com/@aiianer](https://youtube.com/@aiianer)
- **Website:** [aiianer.de](https://aiianer.de)
