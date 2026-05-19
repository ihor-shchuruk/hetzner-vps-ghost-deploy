#!/usr/bin/env bash
# Create the non-root sudo user that owns the Ghost install.

run_user() {
    step "admin user (${GHOST_ADMIN_USER})"

    if ! id -u "$GHOST_ADMIN_USER" >/dev/null 2>&1; then
        adduser --disabled-password --gecos "" "$GHOST_ADMIN_USER"
    fi

    usermod -aG sudo "$GHOST_ADMIN_USER"

    # Passwordless sudo for this user (no TTY/password prompts during
    # ghost install). Drop file is idempotent.
    local sudoers_file="/etc/sudoers.d/90-${GHOST_ADMIN_USER}"
    if [[ ! -f "$sudoers_file" ]]; then
        echo "${GHOST_ADMIN_USER} ALL=(ALL) NOPASSWD:ALL" >"$sudoers_file"
        chmod 0440 "$sudoers_file"
    fi
    visudo -c -f "$sudoers_file" >/dev/null

    # Sync root's authorized_keys to the admin user so the same key works.
    if [[ -f /root/.ssh/authorized_keys ]]; then
        local home; home=$(getent passwd "$GHOST_ADMIN_USER" | cut -d: -f6)
        install -d -m 0700 -o "$GHOST_ADMIN_USER" -g "$GHOST_ADMIN_USER" "$home/.ssh"
        install -m 0600 -o "$GHOST_ADMIN_USER" -g "$GHOST_ADMIN_USER" \
            /root/.ssh/authorized_keys "$home/.ssh/authorized_keys"
    fi

    ok "admin user"
}
