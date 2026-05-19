#!/usr/bin/env bash
# Remote orchestrator. Runs on the VPS as root (or sudo). Sources each
# step from lib/ in order. Every step is idempotent.

set -euo pipefail
IFS=$'\n\t'

# Inputs injected via SSH env (see deploy.sh):
: "${ADMIN_EMAIL:?ADMIN_EMAIL not set by deploy.sh}"
: "${VPS_PUBLIC_IP:?VPS_PUBLIC_IP not set by deploy.sh}"
GHOST_ADMIN_USER="${GHOST_ADMIN_USER:-ghost-admin}"
GHOST_VERSION="${GHOST_VERSION:-}"
UPGRADE="${UPGRADE:-0}"

export ADMIN_EMAIL VPS_PUBLIC_IP GHOST_ADMIN_USER GHOST_VERSION UPGRADE

GHOST_URL="https://${VPS_PUBLIC_IP}.sslip.io"
export GHOST_URL

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$SCRIPT_DIR/lib"

step() { echo; echo "==> $*"; }
ok()   { echo "<== $* OK"; }

on_error() {
    local rc=$?
    echo
    echo "!!! deploy failed (exit $rc). Recent logs:" >&2
    echo "--- journalctl (last 30 lines for ghost units) ---" >&2
    journalctl -u 'ghost_*' -n 30 --no-pager 2>&1 || true
    echo "--- nginx -t ---" >&2
    nginx -t 2>&1 || true
    echo "--- ufw status ---" >&2
    ufw status verbose 2>&1 || true
    exit "$rc"
}
trap on_error ERR

if [[ $EUID -ne 0 ]]; then
    if ! sudo -n true 2>/dev/null; then
        echo "Must run as root or with passwordless sudo." >&2
        exit 1
    fi
    exec sudo -E bash "$0" "$@"
fi

# shellcheck source=lib/preflight.sh
. "$LIB/preflight.sh"
# shellcheck source=lib/prep.sh
. "$LIB/prep.sh"
# shellcheck source=lib/user.sh
. "$LIB/user.sh"
# shellcheck source=lib/firewall.sh
. "$LIB/firewall.sh"
# shellcheck source=lib/mysql.sh
. "$LIB/mysql.sh"
# shellcheck source=lib/node.sh
. "$LIB/node.sh"
# shellcheck source=lib/ghost.sh
. "$LIB/ghost.sh"

run_preflight
run_prep
run_user
run_firewall
run_mysql
run_node
run_ghost

step "smoke test"
if curl -fsS --max-time 10 "${GHOST_URL}/ghost/api/admin/site/" >/dev/null; then
    ok "site responds at ${GHOST_URL}"
else
    echo "Site did not respond at ${GHOST_URL}/ghost/api/admin/site/" >&2
    echo "Check 'journalctl -u ghost_*' and 'nginx -t' on the VPS." >&2
    exit 1
fi

echo
echo "Done. Ghost admin: ${GHOST_URL}/ghost/"
