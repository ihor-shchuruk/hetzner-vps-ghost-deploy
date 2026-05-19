# hetzner-vps-ghost-deploy

A small bash deployment for a personal Ghost blog on a fresh Hetzner Ubuntu 24.04 VPS, reached for admin only over Tailscale SSH and serving HTTP/HTTPS directly on 80/443.

## Prereqs

On the **VPS** (one-time, manual):

- Fresh Ubuntu 24.04 LTS image.
- Tailscale installed and `tailscale up` run — the VPS appears in your tailnet.
- Your laptop's SSH public key in `/root/.ssh/authorized_keys`.
- Hetzner Cloud Firewall (the web-console one) configured to allow inbound 80/443 only. SSH (22) is **not** opened to the public internet; you only reach it over Tailscale.

On your **Mac**:

- `ssh`, `rsync`, Tailscale up and logged in.

## Configure

```bash
cp .env.example .env
$EDITOR .env
```

Fill in at minimum:

- `VPS_HOST` — the Tailscale MagicDNS name (e.g. `ghost-blog.tail-scales.ts.net`) or tailnet IP.
- `VPS_PUBLIC_IP` — the public IPv4 of the VPS. Used to build the `<ip>.sslip.io` hostname (Let's Encrypt-issued cert).
- `ADMIN_EMAIL` — your contact email for Let's Encrypt.
- `SSH_USER` — keep as `root` for the first run; switch to `ghost-admin` afterward.

## Deploy

```bash
./deploy.sh
```

The script syncs `remote/` to the VPS and runs the orchestrator under `sudo`. Every step is idempotent — re-run any time. You should see:

```
==> step name
<== step name OK
```

On success, the last line prints the admin URL (`https://<vps-public-ip>.sslip.io/ghost/`). Open it, create the owner account, and you're live.

## Re-run after an upgrade

```bash
./deploy.sh --upgrade
```

Runs `ghost update` instead of `ghost install`.

## What gets installed

| Component | Purpose |
|---|---|
| `ghost-admin` user | Non-root sudoer that owns the Ghost install (Ghost-CLI refuses to run as root). |
| `unattended-upgrades` | Apt security patches applied automatically. |
| `ufw` | Default-deny inbound; allow 80/443; trust `tailscale0`. |
| MySQL 8 | Bound to `127.0.0.1`; random root password in `/root/.ghost-mysql-root-password` (mode 0600). |
| Node.js 20.x | From NodeSource; pinned major version (bump `NODE_MAJOR` in `remote/lib/node.sh` when Ghost moves). |
| Nginx | Reverse proxy + Let's Encrypt cert, both set up by Ghost-CLI. |
| Ghost | Installed at `/var/www/ghost` via Ghost-CLI, systemd-managed. |

## Out of scope

- **SMTP / email.** Members signups, password resets, and newsletters won't send email until you configure SMTP in `/var/www/ghost/config.production.json` and `ghost restart`.
- **Backups.** Add Restic or a `mysqldump` + content-tarball cron yourself.
- **Hetzner Cloud Firewall.** Configure 80/443 in the Hetzner console; the script only manages host-level `ufw`.
- **Custom domain.** The site comes up at `<vps-public-ip>.sslip.io`. To switch to a real domain later: update DNS, then `ghost setup nginx ssl` on the VPS (or set the new URL and re-run).

## Acceptance checks

After a successful run:

- `curl -I https://<vps-public-ip>.sslip.io/ghost/` returns `200 OK`.
- `ssh root@<public-ip>` (over the public internet, **not** the tailnet) is refused.
- `sudo ufw status` shows: `Anywhere ALLOW 80/tcp`, `Anywhere ALLOW 443/tcp`, `Anywhere on tailscale0 ALLOW`.
- Re-running `./deploy.sh` prints "already configured" / "Ghost present and running — skipping install."

## Layout

```
.
├── deploy.sh             # local entrypoint
├── .env.example
├── remote/
│   ├── install.sh        # orchestrator (runs on the VPS)
│   └── lib/
│       ├── preflight.sh
│       ├── prep.sh
│       ├── user.sh
│       ├── firewall.sh
│       ├── mysql.sh
│       ├── node.sh
│       └── ghost.sh
└── docs/superpowers/specs/
    └── 2026-05-19-hetzner-vps-ghost-deploy-design.md
```
