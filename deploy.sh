#!/usr/bin/env bash
# Local entrypoint: validate config, sync remote/ to the VPS over Tailscale,
# then run the remote orchestrator. Idempotent — safe to re-run.

set -euo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

UPGRADE=0
ENV_FILE="$SCRIPT_DIR/.env"

usage() {
    cat <<EOF
Usage: $(basename "$0") [--upgrade] [--env-file PATH]

Reads config from .env (or --env-file PATH) and CLI flags, then deploys
Ghost to the VPS named in \$VPS_HOST over Tailscale SSH.

Required env vars:
  VPS_HOST         Tailscale MagicDNS name or tailnet IP of the VPS
  VPS_PUBLIC_IP    Public IPv4 of the VPS
  SSH_USER         SSH user (default: root)
  ADMIN_EMAIL      Email for Let's Encrypt registration

Optional env vars:
  GHOST_ADMIN_USER  Non-root sudo user (default: ghost-admin)
  GHOST_VERSION     Pin Ghost to a specific version (default: latest)

Flags:
  --upgrade            Run 'ghost update' instead of 'ghost install'
  --env-file PATH      Path to env file (default: ./.env)
  -h, --help           Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --upgrade) UPGRADE=1; shift ;;
        --env-file) ENV_FILE="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown flag: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -f "$ENV_FILE" ]]; then
    # shellcheck disable=SC1090
    set -a; . "$ENV_FILE"; set +a
fi

: "${VPS_HOST:?VPS_HOST is required (set in .env or environment)}"
: "${VPS_PUBLIC_IP:?VPS_PUBLIC_IP is required}"
: "${ADMIN_EMAIL:?ADMIN_EMAIL is required}"
SSH_USER="${SSH_USER:-root}"
GHOST_ADMIN_USER="${GHOST_ADMIN_USER:-ghost-admin}"
GHOST_VERSION="${GHOST_VERSION:-}"

echo "==> Validating VPS reachability over Tailscale"
if ! ssh -o BatchMode=yes -o ConnectTimeout=10 \
        "${SSH_USER}@${VPS_HOST}" 'true' 2>/dev/null; then
    echo "Cannot SSH to ${SSH_USER}@${VPS_HOST}. Checks:" >&2
    echo "  - is Tailscale up on this Mac and on the VPS?" >&2
    echo "  - is VPS_HOST correct? (try: tailscale status)" >&2
    echo "  - is your SSH key in ${SSH_USER}'s authorized_keys on the VPS?" >&2
    exit 1
fi

REMOTE_DIR="/root/.ghost-deploy"

echo "==> Syncing remote/ to ${VPS_HOST}:${REMOTE_DIR}"
rsync -az --delete \
    -e "ssh -o BatchMode=yes" \
    "$SCRIPT_DIR/remote/" \
    "${SSH_USER}@${VPS_HOST}:${REMOTE_DIR}/"

echo "==> Running remote orchestrator"
ssh -t "${SSH_USER}@${VPS_HOST}" \
    "ADMIN_EMAIL='${ADMIN_EMAIL}' \
     VPS_PUBLIC_IP='${VPS_PUBLIC_IP}' \
     GHOST_ADMIN_USER='${GHOST_ADMIN_USER}' \
     GHOST_VERSION='${GHOST_VERSION}' \
     UPGRADE='${UPGRADE}' \
     bash ${REMOTE_DIR}/install.sh"
