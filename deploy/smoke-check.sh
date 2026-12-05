#!/usr/bin/env bash
set -Eeuo pipefail

readonly HOSTNAME="dacia-freunde-thueringen.de"
readonly WWW_HOSTNAME="www.dacia-freunde-thueringen.de"
readonly SOCKET="/run/dft/gunicorn.sock"
readonly CURRENT="/srv/dft/current"

public_check=0
if [[ "${1:-}" == "--public" ]]; then
    public_check=1
elif [[ -n "${1:-}" ]]; then
    printf 'Usage: %s [--public]\n' "$0" >&2
    exit 2
fi

for unit in \
    postgresql.service \
    nginx.service \
    certbot.timer \
    dft-gunicorn.service \
    dft-backup.timer; do
    systemctl is-enabled --quiet "$unit"
    systemctl is-active --quiet "$unit"
done
nginx -t >/dev/null
[[ -S "$SOCKET" ]]
[[ -s "$CURRENT/staticfiles.json" || -s "/srv/dft/staticfiles/staticfiles.json" ]]

curl --fail --silent --show-error \
    --unix-socket "$SOCKET" \
    --header "Host: $HOSTNAME" \
    --header 'X-Forwarded-Proto: https' \
    --output /dev/null \
    http://localhost/

curl --fail --silent --show-error \
    --unix-socket "$SOCKET" \
    --header "Host: $HOSTNAME" \
    --header 'X-Forwarded-Proto: https' \
    --output /dev/null \
    http://localhost/admin/login/

for legal_path in impressum datenschutz; do
    legal_status="$(curl --fail --silent --show-error \
        --unix-socket "$SOCKET" \
        --header "Host: $HOSTNAME" \
        --header 'X-Forwarded-Proto: https' \
        --output /dev/null --write-out '%{http_code}' \
        "http://localhost/$legal_path/")"
    [[ "$legal_status" == "200" ]]
done

read -r disclaimer_status disclaimer_location < <(
    curl --silent --show-error \
        --unix-socket "$SOCKET" \
        --header "Host: $HOSTNAME" \
        --header 'X-Forwarded-Proto: https' \
        --output /dev/null \
        --write-out '%{http_code} %{redirect_url}\n' \
        http://localhost/haftungsausschluss/
)
[[ "$disclaimer_status" == "301" ]]
[[ "$disclaimer_location" == "http://localhost/impressum/" ]]

if [[ -s /etc/letsencrypt/live/dacia-freunde-thueringen.de/fullchain.pem \
    && -s /etc/letsencrypt/live/dacia-freunde-thueringen.de/privkey.pem \
    && -e /etc/nginx/sites-enabled/dft ]]; then
    curl --fail --silent --show-error \
        --resolve "$HOSTNAME:443:127.0.0.1" \
        --output /dev/null \
        "https://$HOSTNAME/healthz"

    read -r http_status http_redirect < <(
        curl --silent --show-error \
            --resolve "$HOSTNAME:80:127.0.0.1" \
            --output /dev/null \
            --write-out '%{http_code} %{redirect_url}\n' \
            "http://$HOSTNAME/"
    )
    [[ "$http_status" == "301" ]]
    [[ "$http_redirect" == "https://$HOSTNAME/" ]]

    read -r www_status www_redirect < <(
        curl --silent --show-error \
            --resolve "$WWW_HOSTNAME:443:127.0.0.1" \
            --output /dev/null \
            --write-out '%{http_code} %{redirect_url}\n' \
            "https://$WWW_HOSTNAME/"
    )
    [[ "$www_status" == "301" ]]
    [[ "$www_redirect" == "https://$HOSTNAME/" ]]
fi

if [[ "$public_check" -eq 1 ]]; then
    curl --fail --silent --show-error --output /dev/null "https://$HOSTNAME/healthz"
    curl --fail --silent --show-error --output /dev/null "https://$HOSTNAME/"
    curl --fail --silent --show-error --output /dev/null "https://$HOSTNAME/admin/login/"
    curl --fail --silent --show-error --output /dev/null "https://$HOSTNAME/robots.txt"
    curl --fail --silent --show-error --output /dev/null "https://$HOSTNAME/sitemap.xml"

    read -r http_status http_redirect < <(
        curl --silent --show-error \
            --output /dev/null \
            --write-out '%{http_code} %{redirect_url}\n' \
            "http://$HOSTNAME/"
    )
    [[ "$http_status" == "301" ]]
    [[ "$http_redirect" == "https://$HOSTNAME/" ]]

    read -r www_status www_redirect < <(
        curl --silent --show-error \
            --output /dev/null \
            --write-out '%{http_code} %{redirect_url}\n' \
            "https://$WWW_HOSTNAME/"
    )
    [[ "$www_status" == "301" ]]
    [[ "$www_redirect" == "https://$HOSTNAME/" ]]
fi

printf 'Smoke checks passed%s.\n' "$([[ "$public_check" -eq 1 ]] && printf ' (including public HTTPS)' || true)"
