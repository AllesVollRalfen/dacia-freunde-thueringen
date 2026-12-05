#!/usr/bin/env bash
set -Eeuo pipefail

umask 027

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" -eq 0 ]] || die "Run this script as root (for example with sudo)."

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly ENV_DIR="/etc/dft"
readonly ENV_FILE="$ENV_DIR/dft.env"
readonly APP_ROOT="/srv/dft"
readonly DB_NAME="dft"
readonly DB_USER="dft"

[[ -r /etc/os-release ]] || die "Cannot identify the operating system."
# shellcheck disable=SC1091
. /etc/os-release
[[ "${ID:-}" == "ubuntu" && "${VERSION_ID:-}" == "24.04" ]] || die "This bootstrap targets Ubuntu 24.04 only."

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install --yes --no-install-recommends \
    build-essential \
    ca-certificates \
    certbot \
    curl \
    libjpeg-dev \
    libpq-dev \
    libwebp-dev \
    logrotate \
    nginx \
    openssl \
    postgresql \
    postgresql-contrib \
    python3 \
    python3-dev \
    python3-venv \
    rsync \
    ufw

systemctl enable --now postgresql.service nginx.service certbot.timer

if ! getent group dft >/dev/null; then
    groupadd --system dft
fi
if ! id dft >/dev/null 2>&1; then
    useradd \
        --system \
        --gid dft \
        --home-dir "$APP_ROOT" \
        --shell /usr/sbin/nologin \
        dft
fi

install -d -o root -g root -m 0755 "$APP_ROOT"
install -d -o dft -g www-data -m 2775 \
    "$APP_ROOT/releases" \
    "$APP_ROOT/staticfiles" \
    "$APP_ROOT/media"
install -d -o root -g root -m 0700 /var/backups/dft /etc/ssl/dft
install -d -o root -g dft -m 0750 "$ENV_DIR"
install -d -o root -g www-data -m 0755 \
    /var/lib/letsencrypt \
    /var/lib/letsencrypt/.well-known \
    /var/lib/letsencrypt/.well-known/acme-challenge

if [[ ! -e "$ENV_FILE" ]]; then
    django_secret="$(python3 -c 'import secrets; print(secrets.token_urlsafe(64))')"
    postgres_password="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
    env_tmp="$(mktemp "$ENV_DIR/.dft.env.XXXXXX")"
    chmod 0600 "$env_tmp"
    {
        printf 'DJANGO_SETTINGS_MODULE=dft_site.settings.production\n'
        printf 'DJANGO_SECRET_KEY=%s\n' "$django_secret"
        printf 'ALLOWED_HOSTS=dacia-freunde-thueringen.de,www.dacia-freunde-thueringen.de\n'
        printf 'CSRF_TRUSTED_ORIGINS=https://dacia-freunde-thueringen.de,https://www.dacia-freunde-thueringen.de\n'
        printf 'WAGTAILADMIN_BASE_URL=https://dacia-freunde-thueringen.de\n'
        printf 'POSTGRES_DB=%s\n' "$DB_NAME"
        printf 'POSTGRES_USER=%s\n' "$DB_USER"
        printf 'POSTGRES_PASSWORD=%s\n' "$postgres_password"
        printf 'POSTGRES_HOST=127.0.0.1\n'
        printf 'POSTGRES_PORT=5432\n'
        printf 'POSTGRES_CONN_MAX_AGE=60\n'
        printf 'POSTGRES_CONNECT_TIMEOUT=10\n'
        printf 'STATIC_ROOT=/srv/dft/staticfiles\n'
        printf 'MEDIA_ROOT=/srv/dft/media\n'
        printf 'SECURE_HSTS_SECONDS=3600\n'
    } > "$env_tmp"
    chown root:dft "$env_tmp"
    chmod 0640 "$env_tmp"
    mv -- "$env_tmp" "$ENV_FILE"
else
    chown root:dft "$ENV_FILE"
    chmod 0640 "$ENV_FILE"
fi

env_value() {
    local key="$1" line
    line="$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 || true)"
    [[ -n "$line" ]] || die "$key is missing from $ENV_FILE."
    printf '%s' "${line#*=}"
}

configured_db="$(env_value POSTGRES_DB)"
configured_user="$(env_value POSTGRES_USER)"
configured_password="$(env_value POSTGRES_PASSWORD)"
[[ "$configured_db" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "POSTGRES_DB contains unsafe characters."
[[ "$configured_user" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "POSTGRES_USER contains unsafe characters."
[[ "$configured_password" =~ ^[A-Za-z0-9_-]{32,}$ ]] || die "POSTGRES_PASSWORD must be at least 32 URL-safe characters."

sql_file="$(mktemp /tmp/dft-postgres.XXXXXX.sql)"
cleanup_sql() {
    rm -f -- "$sql_file"
}
trap cleanup_sql EXIT
chmod 0600 "$sql_file"
{
    printf 'DO $do$\n'
    printf 'BEGIN\n'
    printf "    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '%s') THEN\n" "$configured_user"
    printf '        CREATE ROLE "%s" LOGIN;\n' "$configured_user"
    printf '    END IF;\n'
    printf 'END\n'
    printf '$do$;\n'
    printf "ALTER ROLE \"%s\" PASSWORD '%s';\n" "$configured_user" "$configured_password"
    printf "SELECT 'CREATE DATABASE \"%s\" OWNER \"%s\"'\n" "$configured_db" "$configured_user"
    printf "WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = '%s')\\gexec\n" "$configured_db"
    printf 'ALTER DATABASE "%s" OWNER TO "%s";\n' "$configured_db" "$configured_user"
} > "$sql_file"
chown postgres:postgres "$sql_file"
runuser -u postgres -- psql --set=ON_ERROR_STOP=1 --file="$sql_file" postgres >/dev/null
rm -f -- "$sql_file"
trap - EXIT

# Isolated website log retention; never change the global journal retention.
install -d -o root -g adm -m 0750 /var/log/dft-nginx
install -d -o root -g root -m 0755 /etc/systemd/journald@dft.conf.d
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-journald.conf" /etc/systemd/journald@dft.conf.d/60-retention.conf
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-logrotate.conf" /etc/logrotate.d/dft-nginx
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-journal-prune.service" /etc/systemd/system/dft-journal-prune.service
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-journal-prune.timer" /etc/systemd/system/dft-journal-prune.timer
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-gunicorn.service" /etc/systemd/system/dft-gunicorn.service
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-backup.service" /etc/systemd/system/dft-backup.service
install -o root -g root -m 0644 "$SCRIPT_DIR/dft-backup.timer" /etc/systemd/system/dft-backup.timer
install -o root -g root -m 0755 "$SCRIPT_DIR/backup.sh" /usr/local/sbin/dft-backup
install -o root -g root -m 0755 "$SCRIPT_DIR/smoke-check.sh" /usr/local/sbin/dft-smoke-check
install -d -o root -g root -m 0755 /etc/letsencrypt/renewal-hooks/deploy
install -o root -g root -m 0755 \
    "$SCRIPT_DIR/certbot-reload-nginx.sh" \
    /etc/letsencrypt/renewal-hooks/deploy/dft-reload-nginx
install -o root -g root -m 0644 "$SCRIPT_DIR/nginx-dft.conf" /etc/nginx/sites-available/dft
install -o root -g root -m 0644 "$SCRIPT_DIR/nginx-dft-http.conf" /etc/nginx/sites-available/dft-http

systemctl daemon-reload
systemctl enable --now dft-backup.timer logrotate.timer dft-journal-prune.timer
if systemctl is-active --quiet systemd-journald@dft.service; then
    systemctl restart systemd-journald@dft.service
fi

if [[ -L /etc/nginx/sites-enabled/default ]]; then
    unlink /etc/nginx/sites-enabled/default
fi

cert_root="/etc/letsencrypt/live/dacia-freunde-thueringen.de"
if [[ -s "$cert_root/fullchain.pem" && -s "$cert_root/privkey.pem" ]]; then
    rm -f /etc/nginx/sites-enabled/dft-http
    ln -sfn /etc/nginx/sites-available/dft /etc/nginx/sites-enabled/dft
    printf 'Nginx HTTPS site enabled with the existing Let\x27s Encrypt certificate.\n'
else
    rm -f /etc/nginx/sites-enabled/dft
    ln -sfn /etc/nginx/sites-available/dft-http /etc/nginx/sites-enabled/dft-http
    printf 'Nginx HTTP challenge site enabled; HTTPS waits for a Let\x27s Encrypt certificate.\n'
fi
nginx -t
systemctl reload nginx.service

printf '\nBootstrap completed.\n'
printf 'Secrets were generated locally in %s and were not printed.\n' "$ENV_FILE"
printf 'UFW was installed but deliberately not enabled. Verify SSH access first; see deploy/RUNBOOK.md.\n'
printf 'No DNS record was changed.\n'
