#!/usr/bin/env bash
set -Eeuo pipefail

umask 027

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

usage() {
    printf 'Usage: sudo %s /absolute/path/content.json.gz /absolute/path/media\n' "$0" >&2
    exit 2
}

[[ "$EUID" -eq 0 ]] || die "Run this script as root (for example with sudo)."
[[ "$#" -eq 2 ]] || usage

readonly FIXTURE="$(realpath "$1")"
readonly MEDIA_SOURCE="$(realpath "$2")"
readonly APP_ROOT="/srv/dft"
readonly CURRENT="$APP_ROOT/current"
readonly MEDIA_TARGET="$APP_ROOT/media"
readonly ENV_FILE="/etc/dft/dft.env"
readonly MARKER="$APP_ROOT/.legacy-import-complete"
readonly HOSTNAME="dacia-freunde-thueringen.de"

[[ -f "$FIXTURE" && -r "$FIXTURE" ]] || die "Fixture is not a readable file: $FIXTURE"
[[ -d "$MEDIA_SOURCE" && -r "$MEDIA_SOURCE" ]] || die "Media source is not a readable directory: $MEDIA_SOURCE"
[[ -L "$CURRENT" && -f "$CURRENT/manage.py" ]] || die "No deployed current release found."
[[ -r "$ENV_FILE" ]] || die "Missing $ENV_FILE."
[[ ! -e "$MARKER" ]] || die "Legacy data was already imported; refusing to run twice."

case "$FIXTURE" in
    *.json.gz) fixture_suffix=".json.gz" ;;
    *.json.bz2) fixture_suffix=".json.bz2" ;;
    *.json.xz) fixture_suffix=".json.xz" ;;
    *.json) fixture_suffix=".json" ;;
    *) die "The fixture must be a Django JSON fixture (optionally compressed)." ;;
esac

exec 9>/run/lock/dft-legacy-import.lock
flock -n 9 || die "Another legacy import is already running."

fixture_work="$(mktemp "$APP_ROOT/.legacy-fixture.XXXXXX$fixture_suffix")"
cleanup_fixture() {
    if [[ -n "${fixture_work:-}" && -f "$fixture_work" ]]; then
        case "$(realpath "$fixture_work")" in
            "$APP_ROOT"/.legacy-fixture.*) rm -f -- "$fixture_work" ;;
            *) printf 'Refusing to remove unexpected fixture path: %s\n' "$fixture_work" >&2 ;;
        esac
    fi
}

gunicorn_stopped=0
cleanup_on_exit() {
    local status=$?
    trap - EXIT
    cleanup_fixture
    if [[ "$gunicorn_stopped" -eq 1 ]]; then
        printf 'Import did not finish; attempting to bring Gunicorn back online.\n' >&2
        if ! systemctl start dft-gunicorn.service; then
            printf 'ERROR: Gunicorn could not be restarted after the failed import.\n' >&2
            status=1
        fi
    fi
    exit "$status"
}
trap cleanup_on_exit EXIT
install -o dft -g dft -m 0640 "$FIXTURE" "$fixture_work"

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

readonly PYTHON="$CURRENT/.venv/bin/python"
readonly MANAGE="$CURRENT/manage.py"
[[ -x "$PYTHON" ]] || die "The current release virtual environment is missing."

run_manage() {
    runuser -u dft -- "$PYTHON" "$MANAGE" "$@"
}

read -r existing_users existing_images existing_pages < <(
    run_manage shell --no-imports -c \
        "from django.contrib.auth import get_user_model; from wagtail.models import Page; from wagtail.images import get_image_model; print(get_user_model().objects.count(), get_image_model().objects.count(), Page.objects.count())"
)

[[ "$existing_users" == "0" ]] || die "Target database already contains users; refusing legacy import."
[[ "$existing_images" == "0" ]] || die "Target database already contains images; refusing legacy import."
[[ "$existing_pages" =~ ^[0-9]+$ && "$existing_pages" -le 2 ]] || die "Target database is not a fresh migrated database."

printf 'Creating a pre-import backup...\n'
/usr/local/sbin/dft-backup

printf 'Stopping Gunicorn for the one-time import...\n'
systemctl stop dft-gunicorn.service
gunicorn_stopped=1

printf 'Copying media without deleting the source...\n'
rsync -a "$MEDIA_SOURCE/" "$MEDIA_TARGET/"
chown -R dft:www-data "$MEDIA_TARGET"
find "$MEDIA_TARGET" -type d -exec chmod 2775 {} +
find "$MEDIA_TARGET" -type f -exec chmod 0664 {} +

source_files="$(find "$MEDIA_SOURCE" -type f -printf '.' | wc -c)"
target_files="$(find "$MEDIA_TARGET" -type f -printf '.' | wc -c)"
source_bytes="$(find "$MEDIA_SOURCE" -type f -printf '%s\n' | awk '{total += $1} END {print total + 0}')"
target_bytes="$(find "$MEDIA_TARGET" -type f -printf '%s\n' | awk '{total += $1} END {print total + 0}')"
[[ "$source_files" == "$target_files" ]] || die "Media file-count mismatch after copy."
[[ "$source_bytes" == "$target_bytes" ]] || die "Media byte-count mismatch after copy."

printf 'Loading the Django fixture...\n'
run_manage loaddata "$fixture_work"

printf 'Rebuilding derived Wagtail indexes...\n'
run_manage update_index --verbosity 1
run_manage rebuild_references_index --verbosity 1

printf 'Updating the default Wagtail site...\n'
run_manage shell --no-imports -c \
    "from wagtail.models import Site; qs=Site.objects.filter(is_default_site=True); assert qs.count() == 1, 'Expected exactly one default site'; site=qs.get(); site.hostname='$HOSTNAME'; site.port=443; site.site_name='Dacia Freunde Thüringen'; site.save(update_fields=['hostname','port','site_name'])"

printf 'Validating migrated content and media...\n'
run_manage shell --no-imports -c \
    "from pathlib import Path; from django.contrib.auth import get_user_model; from wagtail.models import Page,Collection; from wagtail.images import get_image_model; from wagtail.images.models import Rendition; from home.models import NewsPage,EventPage,GalleryImage,TeamMember; counts=(Page.objects.count(),NewsPage.objects.count(),EventPage.objects.count(),GalleryImage.objects.count(),TeamMember.objects.count(),get_image_model().objects.count(),Rendition.objects.count(),get_user_model().objects.filter(is_active=True,is_superuser=True).count()); expected=(12,3,1,11,6,15,49,1); assert counts == expected, f'Content-count mismatch: {counts} != {expected}'; assert not any(Page.find_problems()), f'Page tree problems: {Page.find_problems()}'; assert not any(Collection.find_problems()), f'Collection tree problems: {Collection.find_problems()}'; missing_originals=[i.pk for i in get_image_model().objects.all() if not Path(i.file.path).is_file()]; missing_renditions=[r.pk for r in Rendition.objects.all() if not Path(r.file.path).is_file()]; assert not missing_originals, f'Missing original images: {missing_originals}'; assert not missing_renditions, f'Missing renditions: {missing_renditions}'; print({'pages':counts[0],'news':counts[1],'events':counts[2],'gallery':counts[3],'team':counts[4],'images':counts[5],'renditions':counts[6],'active_superusers':counts[7]})"

fixture_sha256="$(sha256sum "$FIXTURE" | awk '{print $1}')"
marker_tmp="$(mktemp "$APP_ROOT/.legacy-import.XXXXXX")"
{
    printf 'completed_at=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'fixture_sha256=%s\n' "$fixture_sha256"
    printf 'media_files=%s\n' "$target_files"
    printf 'media_bytes=%s\n' "$target_bytes"
} > "$marker_tmp"
chown root:root "$marker_tmp"
chmod 0644 "$marker_tmp"
mv -- "$marker_tmp" "$MARKER"

systemctl start dft-gunicorn.service
gunicorn_stopped=0
/usr/local/sbin/dft-smoke-check

printf 'Legacy content import completed and validated.\n'
printf 'No source file was deleted and no DNS record was changed.\n'
