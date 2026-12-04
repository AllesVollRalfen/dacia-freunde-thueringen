#!/usr/bin/env bash
set -Eeuo pipefail

umask 027

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

usage() {
    printf 'Usage: sudo %s /absolute/path/to/project-source\n' "$0" >&2
    exit 2
}

[[ "$EUID" -eq 0 ]] || die "Run this script as root (for example with sudo)."
[[ "$#" -eq 1 ]] || usage

readonly SOURCE_DIR="$(realpath "$1")"
readonly APP_ROOT="/srv/dft"
readonly RELEASES_DIR="$APP_ROOT/releases"
readonly CURRENT_LINK="$APP_ROOT/current"
readonly PREVIOUS_LINK="$APP_ROOT/previous"
readonly ENV_FILE="/etc/dft/dft.env"

[[ -f "$SOURCE_DIR/manage.py" ]] || die "manage.py was not found in $SOURCE_DIR."
[[ -f "$SOURCE_DIR/dft_site/wsgi.py" ]] || die "dft_site/wsgi.py was not found in $SOURCE_DIR."
[[ -f "$SOURCE_DIR/requirements.txt" ]] || die "requirements.txt was not found in $SOURCE_DIR."
[[ -r "$ENV_FILE" ]] || die "Missing $ENV_FILE. Run bootstrap-ubuntu.sh first."
[[ -f /etc/systemd/system/dft-gunicorn.service ]] || die "Gunicorn service is not installed. Run bootstrap first."

exec 9>/run/lock/dft-deploy.lock
flock -n 9 || die "Another deployment is already running."

load_environment() {
    local line key value
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" == *=* ]] || die "Invalid line in $ENV_FILE."
        key="${line%%=*}"
        value="${line#*=}"
        [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "Invalid variable name in $ENV_FILE."
        export "$key=$value"
    done < "$ENV_FILE"
}

load_environment
: "${DJANGO_SECRET_KEY:?DJANGO_SECRET_KEY is missing from $ENV_FILE}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is missing from $ENV_FILE}"

release_id="$(date -u +%Y%m%d%H%M%S)"
release_dir="$RELEASES_DIR/$release_id"
[[ ! -e "$release_dir" ]] || die "Release already exists: $release_dir"

old_release=""
if [[ -L "$CURRENT_LINK" ]]; then
    old_release="$(readlink -f "$CURRENT_LINK")"
fi

install -d -o dft -g www-data -m 0750 "$release_dir"

cleanup_failed_release() {
    printf 'Deployment failed; incomplete release retained for diagnosis: %s\n' "$release_dir" >&2
}
trap cleanup_failed_release ERR

printf 'Copying project into release %s...\n' "$release_id"
rsync -a \
    --exclude='.git/' \
    --exclude='.env' \
    --exclude='.env.*' \
    --exclude='.release-private/' \
    --exclude='.venv/' \
    --exclude='__pycache__/' \
    --exclude='db.sqlite3' \
    --exclude='db.sqlite3-*' \
    --exclude='media/' \
    --exclude='staticfiles/' \
    "$SOURCE_DIR/" "$release_dir/"
chown -R dft:www-data "$release_dir"
find "$release_dir" -type d -exec chmod 0750 {} +
find "$release_dir" -type f -exec chmod 0640 {} +

printf 'Creating isolated Python environment...\n'
runuser -u dft -- python3 -m venv "$release_dir/.venv"
runuser -u dft -- "$release_dir/.venv/bin/python" -m pip install --upgrade pip wheel
runuser -u dft -- "$release_dir/.venv/bin/python" -m pip install -r "$release_dir/requirements.txt"

cd "$release_dir"
runuser -u dft -- "$release_dir/.venv/bin/python" manage.py check --deploy

if [[ -n "$old_release" && -x /usr/local/sbin/dft-backup ]]; then
    printf 'Creating a pre-deployment backup...\n'
    /usr/local/sbin/dft-backup
fi

printf 'Applying database migrations...\n'
runuser -u dft -- "$release_dir/.venv/bin/python" manage.py migrate --noinput

printf 'Collecting static assets...\n'
runuser -u dft -- "$release_dir/.venv/bin/python" manage.py collectstatic --noinput

atomic_link() {
    local target="$1" link_path="$2" temporary_link
    temporary_link="${link_path}.new.$$"
    rm -f -- "$temporary_link"
    ln -s "$target" "$temporary_link"
    mv -Tf -- "$temporary_link" "$link_path"
}

if [[ -n "$old_release" ]]; then
    atomic_link "$old_release" "$PREVIOUS_LINK"
fi

systemctl daemon-reload
systemctl enable dft-gunicorn.service >/dev/null
atomic_link "$release_dir" "$CURRENT_LINK"

release_healthy=1
if ! systemctl restart dft-gunicorn.service; then
    printf 'Gunicorn failed to restart with the new release.\n' >&2
    release_healthy=0
elif ! /usr/local/sbin/dft-smoke-check; then
    printf 'New release failed its smoke check.\n' >&2
    release_healthy=0
fi

if [[ "$release_healthy" -eq 0 ]]; then
    if [[ -n "$old_release" ]]; then
        printf 'Restoring the previous code symlink. Database migrations are NOT reversed.\n' >&2
        atomic_link "$old_release" "$CURRENT_LINK"
        systemctl restart dft-gunicorn.service || true
    fi
    exit 1
fi

trap - ERR
printf '\nDeployment successful.\n'
printf 'Current release: %s\n' "$release_dir"
if [[ -n "$old_release" ]]; then
    printf 'Previous release: %s\n' "$old_release"
fi
printf 'No DNS record was changed.\n'
