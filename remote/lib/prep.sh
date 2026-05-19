#!/usr/bin/env bash
# System prep: apt upgrade, base packages, unattended-upgrades.

run_prep() {
    step "system prep"

    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get -y -o Dpkg::Options::="--force-confdef" \
                -o Dpkg::Options::="--force-confold" upgrade

    apt-get install -y \
        curl ca-certificates ufw gnupg lsb-release \
        unattended-upgrades

    # Enable unattended-upgrades non-interactively. Both files are
    # provided by the package; re-running this is a no-op.
    cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

    ok "system prep"
}
