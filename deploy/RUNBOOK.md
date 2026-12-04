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
sudo journalctl -u dft-gunicorn -n 100 --no-pager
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

Local backups are written to `/var/backups/dft` and retained for 14 days.

```bash
sudo systemctl start dft-backup.service
sudo journalctl -u dft-backup.service -n 50 --no-pager
```

A local backup does not protect against loss of the VPS. Copy completed backup
directories to an encrypted off-server target and perform a restore drill into
a temporary PostgreSQL database. Verify `SHA256SUMS` before restoring.

## 7. Rollback

`/srv/dft/previous` points to the prior code release. A code rollback does not
reverse database migrations. Back up first and verify schema compatibility.

For a domain rollback, restore the recorded STRATO A and AAAA values above and
keep the `www` CNAME. DNS rollback is a separate, explicitly approved action.
