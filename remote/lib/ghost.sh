#!/usr/bin/env bash
# Install Nginx, ghost-cli, and run 'ghost install' (or 'ghost update' on
# re-runs / --upgrade). Idempotent.

GHOST_DIR="/var/www/ghost"

run_ghost() {
    step "Nginx"
    export DEBIAN_FRONTEND=noninteractive
    apt-get install -y nginx
    systemctl enable --now nginx
    ok "Nginx"

    step "ghost-cli"
    if ! command -v ghost >/dev/null 2>&1; then
        npm install -g ghost-cli@latest
    fi
    ok "ghost-cli $(ghost --version 2>/dev/null | head -n1)"

    step "Ghost site (${GHOST_URL})"

    install -d -o "$GHOST_ADMIN_USER" -g "$GHOST_ADMIN_USER" -m 0775 "$GHOST_DIR"

    local pw; pw=$(cat /root/.ghost-mysql-root-password)

    # Already installed? Either update (on --upgrade) or no-op.
    if sudo -u "$GHOST_ADMIN_USER" -H bash -c \
            "cd '$GHOST_DIR' && ghost ls 2>/dev/null | grep -q running"; then
        if [[ "$UPGRADE" == "1" ]]; then
            echo "Ghost present — running 'ghost update'."
            sudo -u "$GHOST_ADMIN_USER" -H bash -c \
                "cd '$GHOST_DIR' && ghost update ${GHOST_VERSION:+v$GHOST_VERSION} --no-prompt"
        else
            echo "Ghost present and running — skipping install. (Pass --upgrade to update.)"
            sudo -u "$GHOST_ADMIN_USER" -H bash -c "cd '$GHOST_DIR' && ghost ls"
        fi
        ok "Ghost site"
        return
    fi

    local version_arg=""
    if [[ -n "$GHOST_VERSION" ]]; then
        version_arg="--version $GHOST_VERSION"
    fi

    sudo -u "$GHOST_ADMIN_USER" -H \
        MYSQL_ROOT_PW="$pw" \
        URL="$GHOST_URL" \
        EMAIL="$ADMIN_EMAIL" \
        VARG="$version_arg" \
        DIR="$GHOST_DIR" \
        bash -c '
            cd "$DIR"
            # shellcheck disable=SC2086
            ghost install $VARG \
                --no-prompt \
                --no-stack \
                --url "$URL" \
                --db mysql \
                --dbhost 127.0.0.1 \
                --dbuser root \
                --dbpass "$MYSQL_ROOT_PW" \
                --dbname ghost_prod \
                --process systemd \
                --sslemail "$EMAIL" \
                --start
        '

    ok "Ghost site"
}
