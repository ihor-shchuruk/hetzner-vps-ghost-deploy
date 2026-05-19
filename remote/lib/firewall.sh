#!/usr/bin/env bash
# Host firewall: default-deny inbound; allow 80/443 from anywhere;
# trust the tailscale0 interface (so SSH only works over the tailnet).

run_firewall() {
    step "ufw"

    if ! ip link show tailscale0 >/dev/null 2>&1; then
        echo "tailscale0 interface not found. Install + 'tailscale up' first." >&2
        echo "(Without it, enabling ufw will lock you out of SSH.)" >&2
        exit 1
    fi

    ufw --force default deny incoming
    ufw --force default allow outgoing
    ufw allow in on tailscale0
    ufw allow 80/tcp
    ufw allow 443/tcp

    # 'ufw --force enable' is idempotent (no-op if already enabled).
    ufw --force enable

    ok "ufw"
}
