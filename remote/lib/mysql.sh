#!/usr/bin/env bash
# Install MySQL 8, set a random root password (or reuse the stored one),
# bind to 127.0.0.1.

MYSQL_PW_FILE="/root/.ghost-mysql-root-password"

run_mysql() {
    step "MySQL"

    if [[ ! -f "$MYSQL_PW_FILE" ]]; then
        install -m 0600 /dev/null "$MYSQL_PW_FILE"
        # 32 chars, no shell-fragile symbols (/, +, =, quotes, backslash).
        LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 >"$MYSQL_PW_FILE"
        echo >>"$MYSQL_PW_FILE"
    fi
    local pw; pw=$(cat "$MYSQL_PW_FILE")

    export DEBIAN_FRONTEND=noninteractive
    apt-get install -y mysql-server

    systemctl enable --now mysql

    # Ensure MySQL is bound to localhost only.
    local cnf=/etc/mysql/mysql.conf.d/mysqld.cnf
    if [[ -f "$cnf" ]] && ! grep -Eq '^bind-address[[:space:]]*=[[:space:]]*127\.0\.0\.1' "$cnf"; then
        sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' "$cnf"
        if ! grep -Eq '^bind-address' "$cnf"; then
            printf '\nbind-address = 127.0.0.1\n' >>"$cnf"
        fi
        systemctl restart mysql
    fi

    # Authenticate via stored password if possible; else via auth_socket
    # (fresh install) and set the password.
    if mysql -uroot -p"$pw" -e "SELECT 1" >/dev/null 2>&1; then
        :
    elif mysql -uroot -e "SELECT 1" >/dev/null 2>&1; then
        mysql -uroot <<SQL
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${pw}';
FLUSH PRIVILEGES;
SQL
    else
        echo "Cannot authenticate to MySQL — stored password doesn't work" >&2
        echo "and socket auth was rejected. Check ${MYSQL_PW_FILE} matches reality." >&2
        exit 1
    fi

    ok "MySQL"
}
