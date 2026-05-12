# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.0.0] — 2026-05-12

### Initial release

The first public release. Battle-tested through real deployments to Hetzner Cloud.

### Added
- `setup-local-ssh-keygen.sh` / `.ps1` — Phase 1: generate ed25519 SSH keypair (macOS/Linux/Windows)
- `setup-local-ssh-config.sh` / `.ps1` — Phase 3: write SSH config entry with smart key-detection (finds any key with a `.pub` pair, supports custom paths)
- `harden-server.sh` — Phase 4: create sudo user, copy SSH key, disable root SSH, disable password SSH, install fail2ban + unattended-upgrades, configure UFW
- `install-hermes.sh` — Phase 6: install Docker if missing, generate API key + dashboard password, write `docker-compose.yml` and `Caddyfile`, run Hermes setup wizard, start the stack
- Complete bilingual documentation (`README.md` / `README.de.md`, `docs/DEPLOYMENT.en.md` / `docs/DEPLOYMENT.de.md`)
- Hetzner Cloud Firewall setup as Phase 2b — defense in depth at the network layer
- Comprehensive troubleshooting section covering:
  - Let's Encrypt cert failures (timeout, rate limit, firewall blocks)
  - Permission issues on `.env` after sudo install
  - "REMOTE HOST IDENTIFICATION HAS CHANGED" on IP reuse
  - Windows-specific SSH issues (ssh-agent service, NTFS ACLs)
- Security audit section in deployment guide — honest tradeoff analysis
- MIT License
- Contributing guidelines

### Notes
- Tested on Ubuntu 22.04 and 24.04 as the server OS
- Tested with macOS, Pop!_OS / Ubuntu (Linux), and Windows 11 as clients
- Initial public deployment by [@aiianer](https://aiianer.de) for the Aiianer Skool community

[1.0.0]: https://github.com/oliverhees/hermes-agent-oneshot-installer/releases/tag/v1.0.0
