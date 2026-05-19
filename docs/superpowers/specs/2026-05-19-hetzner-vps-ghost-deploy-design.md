# Hetzner VPS Ghost Deploy — Design

**Date:** 2026-05-19
**Status:** Draft for review

## Goal

A small repo with a bash script — run from a Mac over Tailscale SSH — that turns a fresh Ubuntu 24.04 Hetzner VPS into a working Ghost blog. SSH is reachable only via Tailscale; HTTP/HTTPS is served directly from the VPS on 80/443.

## Approved decisions (recap)

| Topic | Choice |
|---|---|
| SSH tunnel | Tailscale mesh; VPS reachable on tailnet, no public SSH |
| Public access | Direct 80/443 on VPS |
| Ghost install | Ghost-CLI on host (Ubuntu 24.04) |
| Reverse proxy / TLS | Nginx + Let's Encrypt via Ghost-CLI (no Caddy) |
| Domain / DNS | `<VPS_PUBLIC_IP>.sslip.io` stand-in; real domain swappable later |
| SMTP | None in v1 (`--mail None`) |
| Run location | Local laptop; SSH into VPS over Tailscale |
| Hetzner Cloud Firewall | Configured manually in console — out of scope for the script |
| Backups | None in v1 |
| Ops profile | Pragmatic defaults (see Section 4) |

## Section 1 — Architecture

A small repo containing a bash deployment script you run from your Mac. The script SSHes to the VPS over Tailscale and runs a remote bootstrap that turns a fresh Ubuntu 24.04 box into a working Ghost install.

- **Local side (`deploy.sh`):** validates config (env vars / `.env`), checks Tailscale reachability to the VPS, then pipes the remote script over SSH and executes it (`ssh "$VPS_HOST" 'bash -s' < remote/install.sh`).
- **Remote side (`remote/install.sh` + helpers):** does the actual work on the VPS. Idempotent — safe to re-run. Each step is its own helper file (`prep.sh`, `firewall.sh`, `mysql.sh`, `ghost.sh`, etc.) sourced by `install.sh` so each unit is small and reviewable on its own.
- **No agents/daemons of our own:** Ghost runs under its own systemd unit (set up by Ghost-CLI); we don't add anything that needs to keep running.

## Section 2 — Inputs & config

Script reads from a `.env` file (gitignored) and/or CLI flags.

**Required:**

- `VPS_HOST` — Tailscale MagicDNS name or tailnet IP of the VPS (used by `ssh`).
- `VPS_PUBLIC_IP` — the public IPv4. Used to build the `<ip>.sslip.io` hostname and as a sanity check.
- `SSH_USER` — defaults to `root` (first run); can be set to the admin user on subsequent runs.
- `ADMIN_EMAIL` — used for Let's Encrypt registration and as the contact email passed to `ghost install`.

**Optional:**

- `GHOST_ADMIN_USER` — non-root sudo user created on the VPS to own the Ghost install. Defaults to `ghost-admin`.
- `GHOST_VERSION` — pin to a specific Ghost version; defaults to latest.
- `--upgrade` flag — re-run path that calls `ghost update` instead of `ghost install`.

A `.env.example` ships in the repo. `.env` and any generated secrets are gitignored.

## Section 3 — Remote bootstrap steps

The remote script runs these in order, each idempotent and clearly logged with `==> step name`:

1. **Pre-flight checks** — confirm Ubuntu 24.04, confirm public IP reachable, abort early if not root or sudoer.
2. **System prep** — `apt update && apt -y upgrade`, install base packages (`curl ca-certificates ufw gnupg lsb-release`), enable `unattended-upgrades` for security patches.
3. **Admin user** — create `ghost-admin` with sudo and the deployer's SSH key (copied from `root`'s `authorized_keys`). Ghost-CLI refuses to run as root, so this user owns the install.
4. **Firewall (ufw)** — default-deny inbound; allow 80/443 from anywhere; allow everything on the `tailscale0` interface (so SSH works only over the tailnet); enable ufw. The Hetzner Cloud Firewall is assumed already configured by hand.
5. **MySQL 8** — install, set a random root password, persist it to `/root/.ghost-mysql-root-password` (mode 600), bind MySQL to `127.0.0.1`.
6. **Node.js** — install the major version Ghost currently requires (read from the Ghost docs version matrix at script-write time; pin a known-good version in the script and bump it explicitly when Ghost moves).
7. **Nginx** — `apt install nginx`. Ghost-CLI will write the vhost.
8. **Ghost-CLI** — `npm install -g ghost-cli@latest`.
9. **Ghost install** — as `ghost-admin`, `mkdir -p /var/www/ghost && cd /var/www/ghost`, then run `ghost install` non-interactively with: `--url https://<VPS_PUBLIC_IP>.sslip.io`, MySQL creds, `--process systemd`, `--mail None`, Let's Encrypt email = `$ADMIN_EMAIL`. Detect "already installed" and skip (or run `ghost update` if `--upgrade`).
10. **Smoke test** — from the VPS, `curl -fsS https://<host>/ghost/api/admin/site/` and report the admin URL (`https://<host>/ghost/`).

## Section 4 — Error handling & re-runs

- `set -euo pipefail` and `IFS=$'\n\t'` in both local and remote scripts. Any failed command aborts.
- Every step logs `==> step name` before it starts and `<== step name OK` after. On failure, the trap dumps the last 50 lines of the most relevant log (`journalctl -u ghost_*`, `mysql --print-defaults`, `nginx -t`) so re-runs are debuggable.
- **Idempotency checks** rather than blind "skip if exists":
  - User exists? Verify it has sudo and the right SSH key, fix if drift.
  - ufw enabled with our rule set? Add missing rules only.
  - MySQL root password file present? Reuse it (don't reset).
  - `ghost install` already done in `/var/www/ghost`? Print `ghost ls` and exit 0 (or run `ghost update` if `--upgrade` flag).
- Secrets (MySQL root pw, etc.) live only on the VPS in `/root/` with mode 600. Never echoed to stdout, never copied back to the Mac.

**Ops profile (pragmatic defaults):** Ubuntu 24.04 LTS, non-root `ghost-admin` sudo user, MySQL 8 with random root password stored on the host, `unattended-upgrades` on, **no** fail2ban (Ghost admin is rate-limited; ufw + Tailscale-only SSH already shrink the attack surface), Node at Ghost's recommended version.

## Section 5 — Repo layout & testing

```
hetzner-vps-ghost-deploy/
├── deploy.sh                    # local entrypoint (validates env, SSHes to VPS)
├── remote/
│   ├── install.sh               # remote orchestrator, sources helpers
│   └── lib/
│       ├── preflight.sh         # OS + IP + privilege checks
│       ├── prep.sh              # apt update, base packages, unattended-upgrades
│       ├── user.sh              # create ghost-admin sudo user
│       ├── firewall.sh          # ufw rules (allow 80/443, tailscale0 trusted)
│       ├── mysql.sh             # install + secure MySQL 8
│       ├── node.sh              # install pinned Node major
│       └── ghost.sh             # ghost-cli + ghost install (idempotent)
├── .env.example
├── .gitignore                   # ignores .env
└── README.md                    # prereqs + how to run
```

**Testing approach:**

- **Static:** `shellcheck` on every `.sh` file. Add it as a make/just target so it runs locally.
- **Functional:** the real test is a single fresh-VPS run. Manual acceptance checks:
  - Ghost admin loads over HTTPS at `https://<VPS_PUBLIC_IP>.sslip.io/ghost/`.
  - `ufw status` shows the expected rules.
  - SSH from a non-tailnet network is refused.
  - Re-running `./deploy.sh` against the same VPS is a no-op (every step logs "already configured" or equivalent).
- No CI integration test against a live VPS — too expensive and slow for a one-shot deploy script.
- A short README documents prereqs (Tailscale installed + authenticated on the VPS, public IP known, Ubuntu 24.04 fresh image) and the exact `./deploy.sh` invocation.

## Out of scope (v1)

- SMTP / email — Ghost membership, password-reset, and newsletter emails won't send until SMTP is added later.
- Backups — no `mysqldump` cron, no offsite push. Layer Restic / Hetzner Storage Box on later.
- Hetzner Cloud Firewall management via API — assumed configured by hand in the Hetzner console.
- Custom domain — `<VPS_PUBLIC_IP>.sslip.io` is the v1 hostname; swapping to a real domain is a separate re-run.
- fail2ban and other hardening beyond the pragmatic-defaults bundle.
