#!/usr/bin/env bash
set -Eeuo pipefail

umask 077

readonly ENV_FILE="/etc/dft/dft.env"
readonly BACKUP_ROOT="/var/backups/dft"
readonly MEDIA_DIR="/srv/dft/media"
readonly CURRENT_LINK="/srv/dft/current"
readonly RETENTION_DAYS="${RETENTION_DAYS:-14}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" -eq 0 ]] || die "This backup must run as root."
[[ -r "$ENV_FILE" ]] || die "Missing $ENV_FILE."
[[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] || die "RETENTION_DAYS must be a non-negative integer."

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

: "${POSTGRES_DB:?POSTGRES_DB is missing from $ENV_FILE}"
: "${POSTGRES_USER:?POSTGRES_USER is missing from $ENV_FILE}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is missing from $ENV_FILE}"
: "${POSTGRES_HOST:?POSTGRES_HOST is missing from $ENV_FILE}"
: "${POSTGRES_PORT:?POSTGRES_PORT is missing from $ENV_FILE}"

install -d -o root -g root -m 0700 "$BACKUP_ROOT"
[[ "$(realpath "$BACKUP_ROOT")" == "/var/backups/dft" ]] || die "Unexpected backup root."

stamp="$(date -u +%Y%m%dT%H%M%SZ)-$$"
work_dir="$(mktemp -d "$BACKUP_ROOT/.incomplete.XXXXXX")"
final_dir="$BACKUP_ROOT/$stamp"

cleanup() {
    if [[ -n "${work_dir:-}" && -d "$work_dir" ]]; then
        case "$(realpath "$work_dir")" in
            "$BACKUP_ROOT"/.incomplete.*) rm -rf -- "$work_dir" ;;
            *) printf 'Refusing to remove unexpected path: %s\n' "$work_dir" >&2 ;;
        esac
    fi
}
trap cleanup EXIT

printf 'Creating PostgreSQL backup...\n'
PGPASSWORD="$POSTGRES_PASSWORD" pg_dump \
    --host="$POSTGRES_HOST" \
    --port="$POSTGRES_PORT" \
    --username="$POSTGRES_USER" \
    --format=custom \
    --file="$work_dir/database.dump" \
    "$POSTGRES_DB"
pg_restore --list "$work_dir/database.dump" > "$work_dir/database.contents"

printf 'Creating media backup...\n'
install -d -m 0700 "$work_dir/media"
rsync -a --delete "$MEDIA_DIR/" "$work_dir/media/"
tar --create --gzip --file="$work_dir/media.tar.gz" --directory="$work_dir" media
rm -rf -- "$work_dir/media"

if [[ -L "$CURRENT_LINK" ]]; then
    readlink -f "$CURRENT_LINK" > "$work_dir/current-release.txt"
    if [[ -x "$CURRENT_LINK/.venv/bin/pip" ]]; then
        "$CURRENT_LINK/.venv/bin/pip" freeze > "$work_dir/python-packages.txt"
    fi
fi

(
    cd "$work_dir"
    sha256sum database.dump media.tar.gz > SHA256SUMS
)
mv -- "$work_dir" "$final_dir"
work_dir=""

printf 'Backup completed: %s\n' "$final_dir"

# Retention is deliberately restricted to timestamped directories directly
# below the fixed backup root.
while IFS= read -r -d '' candidate; do
    [[ "$(dirname "$(realpath "$candidate")")" == "$BACKUP_ROOT" ]] || die "Unsafe retention candidate: $candidate"
    printf 'Removing expired local backup: %s\n' "$candidate"
    rm -rf -- "$candidate"
done < <(
    find "$BACKUP_ROOT" \
        -mindepth 1 \
        -maxdepth 1 \
        -type d \
        -regextype posix-extended \
        -regex '.*/[0-9]{8}T[0-9]{6}Z-[0-9]+' \
        -mtime "+$RETENTION_DAYS" \
        -print0
)
