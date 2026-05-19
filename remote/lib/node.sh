#!/usr/bin/env bash
# Install Node.js from NodeSource. Pinned to a Ghost-supported major.
# Bump NODE_MAJOR explicitly when Ghost's required version moves.

NODE_MAJOR=20

run_node() {
    step "Node.js ${NODE_MAJOR}.x"

    local current=""
    if command -v node >/dev/null 2>&1; then
        current=$(node -v | sed -E 's/^v([0-9]+).*/\1/')
    fi

    if [[ "$current" == "$NODE_MAJOR" ]]; then
        ok "Node.js (already on v${current}.x)"
        return
    fi

    install -d -m 0755 /etc/apt/keyrings
    if [[ ! -f /etc/apt/keyrings/nodesource.gpg ]]; then
        curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
            | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg
    fi
    echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
        >/etc/apt/sources.list.d/nodesource.list

    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y nodejs

    ok "Node.js $(node -v)"
}
