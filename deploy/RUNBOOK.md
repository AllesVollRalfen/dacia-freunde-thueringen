# DFT production runbook

This runbook targets Ubuntu 24.04 and the canonical URL
`https://dacia-freunde-thueringen.de`. It does not change DNS by itself.
`www.dacia-freunde-thueringen.de` redirects permanently to the apex domain.

## 1. Bootstrap the VPS

Upload or clone the project to a temporary source directory on the VPS, then run:

```bash
sudo bash ./deploy/bootstrap-ubuntu.sh
```

The bootstrap creates the `dft` service account, `/srv/dft`, a local
PostgreSQL database, systemd units, nightly local backups and
`/etc/dft/dft.env`. Django and PostgreSQL secrets are generated on the VPS and
are never printed. Back up that file securely outside the VPS; never commit or
paste it into chat.

Until a Let's Encrypt certificate exists, the bootstrap enables only the
HTTP challenge site. It serves `/.well-known/acme-challenge/` from
`/var/lib/letsencrypt` and otherwise returns 404. The production application
is not exposed over unencrypted HTTP.

UFW is deliberately not enabled automatically. Verify SSH first, then allow
the actual SSH port plus Nginx before enabling it:

```bash
sudo ufw allow OpenSSH
sudo ufw allow "Nginx Full"
sudo ufw enable
sudo ufw status verbose
```

## 2. STRATO DNS cutover and Let's Encrypt

Current rollback values captured before cutover:

```text
A      217.160.0.123
AAAA   2001:8d8:100f:f000::200
www    CNAME dacia-freunde-thueringen.de
TTL    300 seconds
```

Only after explicit approval, change the apex A record to `31.70.110.102` and
the apex AAAA record to `2a01:239:4c6:9400::1` (or remove AAAA until IPv6 has
been verified). Keep `www` as a CNAME to the apex domain.

Wait until both the apex and `www` resolve to the VPS from public resolvers.
Then request the certificate, replacing the email address with an approved
operational address:

```bash
sudo certbot certonly \
  --webroot -w /var/lib/letsencrypt \
  --cert-name dacia-freunde-thueringen.de \
  -d dacia-freunde-thueringen.de \
  -d www.dacia-freunde-thueringen.de \
  --email you@example.invalid \
  --agree-tos --no-eff-email --non-interactive
```

Run the bootstrap again. It detects the certificate, replaces the HTTP-only
site with the final HTTPS configuration, validates Nginx and reloads it.
Test renewal without changing the live certificate:

```bash
sudo certbot renew --dry-run
```

The bootstrap installs a Certbot deploy hook that first validates the complete
Nginx configuration and then reloads Nginx after a successful renewal. Verify
that the renewal timer and hook are present:

```bash
sudo systemctl status certbot.timer --no-pager
sudo test -x /etc/letsencrypt/renewal-hooks/deploy/dft-reload-nginx
```

## Production deploy per GitHub Actions

Der manuell startbare GitHub-Actions-Workflow (mit dediziertem, eingeschränktem SSH-Deploy-Schlüssel) ist in [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md) beschrieben. Die dortige einmalige Server-/Secret-Einrichtung ist erforderlich, bevor der erste Workflow gestartet werden kann. Bestehende manuelle Deploys über das folgende Skript bleiben weiterhin möglich.

## 3. Deploy a release

```bash
sudo bash ./deploy/deploy.sh /absolute/path/to/project
```

Each release gets its own virtual environment under `/srv/dft/releases`.
Persistent uploads live in `/srv/dft/media`; collected assets live in
`/srv/dft/staticfiles`. The script runs Django deployment checks, takes a
pre-deploy backup when replacing an existing release, applies migrations,
collects static files, switches the `current` symlink atomically, restarts
Gunicorn and performs local smoke checks.

### Bildschutz auf dem VPS

Für eine bestehende Installation zuerst die Anwendung mit **DFT Production Deploy** aktualisieren. So verwendet der Link im CMS bereits die Wagtail-Vorschau mit Rechteprüfung, wenn die alten Medienadressen gesperrt werden. Das reguläre Deployment aktualisiert die Nginx-Konfiguration **nicht**. Bei einer Neuinstallation übernimmt das Bootstrap-Skript die Konfiguration.

Auf dem bestehenden VPS einmalig als Administrator die geprüfte Fassung aus dem passenden Checkout mit der aktiven Konfiguration vergleichen. Lokale Anpassungen erhalten. Nur fortfahren, wenn der Unterschied ausschließlich die erwarteten Bildregeln enthält.

```bash
cd /etc/nginx/sites-available
cfg=/var/lib/dft-ci/source/deploy/nginx-dft.conf
sudo diff -u dft "$cfg"
```

```bash
backup="dft.before-images-$(date +%Y%m%d%H%M%S)"
sudo cp -p dft "$backup" &&
sudo install -o root -g root -m 0644 "$cfg" dft &&
if sudo nginx -t && sudo systemctl reload nginx; then
    echo "Sicherung: $backup"
else
    sudo cp -p "$backup" dft && sudo nginx -t && sudo systemctl reload nginx
fi
```

Anschließend in einem frischen Browserfenster prüfen. Die Galerie muss Bilder anzeigen, der direkte Aufruf eines bekannten Uploads unter `/media/original_images/` und einer `.original.`-Kopie muss 404 liefern. Eine angemeldete Person mit Bearbeitungsrecht kann im CMS den Dateinamen öffnen. Bei einem Fehler die Sicherung zurückkopieren, mit `nginx -t` prüfen und Nginx neu laden.

Die Sperre für Originale ist unabhängig von Browser-Headern. Bei den öffentlichen Webbildern blockiert Nginx nur direkte Navigationen, die sich anhand von `Sec-Fetch-Dest` erkennen lassen. Die Bilddaten selbst bleiben für die Darstellung öffentlich. Vorher gespeicherte Antworten können im Cache verbleiben.

### Apply the privacy configuration on an existing VPS

Before deploying a release containing the new privacy notice, apply the
updated bootstrap from the same Git revision. A regular code deployment alone
does not install the revised Nginx configuration, systemd units or logrotate rules.

```bash
sudo bash ./deploy/bootstrap-ubuntu.sh
sudo bash ./deploy/deploy.sh /absolute/path/to/project
sudo nginx -t
sudo logrotate --debug /etc/logrotate.d/dft-nginx
sudo systemctl is-enabled logrotate.timer dft-journal-prune.timer dft-backup.timer
sudo systemctl start dft-journal-prune.service
sudo systemctl status dft-journal-prune.service --no-pager
sudo journalctl --namespace=dft -u dft-gunicorn -n 20 --no-pager
sudo ls -l /var/log/dft-nginx
```

Check that a normal request writes to the dedicated Nginx access log without
query strings and that Gunicorn errors reach the isolated journal. Nginx
rotates daily with six archived files plus the active file; the dedicated
journal uses daily rotation/pruning and a seven-day retention target. Rotation
is file-based, not per-entry; verify the oldest retained data after a full
rotation cycle and investigate timer failures. Historical entries in shared
Nginx logs and the default journal are not migrated or purged automatically.
Review their retention separately; do not delete unrelated system logs.
Review any additional service or off-server logging separately. For specific
security incidents preserve only the necessary evidence separately, restrict
access, document the purpose and establish an incident-specific deletion date.
Do not consider the public privacy notice final until the operational checks
in deploy/PRIVACY.md are completed.

## 4. Import existing content and media

Run exactly once against a fresh PostgreSQL database:

```bash
sudo bash ./deploy/import-legacy-data.sh \
  /absolute/path/content.json.gz \
  /absolute/path/media
```

The import takes a backup, stops Gunicorn, copies media without deleting the
source, loads the fixture, rebuilds Wagtail indexes, sets the default site to
`dacia-freunde-thueringen.de:443`, validates the expected object counts and
image files, then writes `/srv/dft/.legacy-import-complete`.

## 5. Inspect and test

```bash
sudo systemctl status dft-gunicorn --no-pager
sudo systemctl is-enabled \
  dft-gunicorn nginx postgresql certbot.timer dft-backup.timer
sudo journalctl --namespace=dft -u dft-gunicorn -n 100 --no-pager
sudo nginx -t
sudo /usr/local/sbin/dft-smoke-check
sudo systemctl status dft-backup.timer --no-pager
```

Only after DNS and HTTPS are live:

```bash
sudo /usr/local/sbin/dft-smoke-check --public
```

Also test the Wagtail login, an image upload, an article draft, publication and
persistence after a Gunicorn restart.

## 6. Backups and restore drills

Local backups are written to `/var/backups/dft`. Completed backups older than 14 days are removed after a successful backup; monitor the nightly timer and failures to ensure retention. Apply an equivalent documented retention rule to any off-server copies.

```bash
sudo systemctl start dft-backup.service
sudo journalctl -u dft-backup.service -n 50 --no-pager
```

A local backup does not protect against loss of the VPS. Copy completed backup
directories to an encrypted off-server target and perform a restore drill into
a temporary PostgreSQL database. Verify `SHA256SUMS` before restoring.

Verify the newest completed backup without touching production data:

```bash
backup_dir="$(sudo find /var/backups/dft -mindepth 1 -maxdepth 1 \
  -type d -name '20*T*-*' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)"
sudo test -n "$backup_dir"
sudo sh -c 'cd "$1" && sha256sum --check SHA256SUMS' sh "$backup_dir"
sudo pg_restore --list "$backup_dir/database.dump" >/dev/null
```

For a non-destructive database restore drill, use a dedicated scratch database.
The name below is deliberately not the production database:

```bash
sudo -u postgres dropdb --if-exists dft_restore_test
sudo -u postgres createdb --owner=dft dft_restore_test
sudo -u postgres pg_restore \
  --exit-on-error --no-owner --role=dft \
  --dbname=dft_restore_test "$backup_dir/database.dump"
sudo -u postgres psql --dbname=dft_restore_test \
  --command='SELECT COUNT(*) AS wagtail_pages FROM wagtailcore_page;'
```

Inspect the media archive in a temporary directory instead of extracting over
the live uploads:

```bash
restore_dir="$(mktemp -d /tmp/dft-media-restore.XXXXXX)"
sudo tar --extract --gzip --file="$backup_dir/media.tar.gz" \
  --directory="$restore_dir" --no-same-owner --no-same-permissions
sudo find "$restore_dir/media" -type f | head
```

Dropping `dft_restore_test` and removing the temporary media directory is safe
only after the drill has been reviewed. Restoring into the production database
or `/srv/dft/media` requires an approved maintenance window, a fresh backup and
the application stopped; never point `pg_restore --clean` at the live database.

## 7. Rollback

`/srv/dft/previous` points to the prior code release. A code rollback does not
reverse database migrations. Back up first and verify schema compatibility.

For a domain rollback, restore the recorded STRATO A and AAAA values above and
keep the `www` CNAME. DNS rollback is a separate, explicitly approved action.
