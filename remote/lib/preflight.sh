#!/usr/bin/env bash
# Pre-flight checks: OS, public IP reachability, privilege.

run_preflight() {
    step "preflight"

    if [[ ! -f /etc/os-release ]]; then
        echo "Not a systemd Linux (/etc/os-release missing)." >&2
        exit 1
    fi
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
        echo "Expected Ubuntu 24.04, got ${ID:-?} ${VERSION_ID:-?}." >&2
        exit 1
    fi

    if [[ -z "${VPS_PUBLIC_IP// }" ]]; then
        echo "VPS_PUBLIC_IP is empty." >&2
        exit 1
    fi

    if ! ip -4 addr show | grep -qw "$VPS_PUBLIC_IP"; then
        echo "Warning: VPS_PUBLIC_IP=${VPS_PUBLIC_IP} not bound to any local interface." >&2
        echo "Continuing anyway (Hetzner sometimes uses 1:1 NAT)." >&2
    fi

    ok "preflight"
}
