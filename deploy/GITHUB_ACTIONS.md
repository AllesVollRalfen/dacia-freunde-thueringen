# GitHub Actions: DFT auf STRATO deployen

Der Workflow `.github/workflows/deploy-production.yml` deployt **nur nach einem bewussten Klick** auf „Run workflow“, nur den neuesten Commit von `main`. Er ersetzt **nicht** das vorhandene Release-Skript: Backup, Django-Checks, Migrationen, `collectstatic`, Gunicorn-Neustart und lokaler Smoke-Test laufen weiterhin über `deploy/deploy.sh`. Ein öffentlicher HTTPS-Smoke-Test folgt. Datenbank und `/srv/dft/media` bleiben erhalten.

## Einmalig: SSH-Deploy-Schlüssel

Auf deinem **eigenen Rechner** ein neues, ausschließlich für GitHub Actions verwendetes Ed25519-Schlüsselpaar erzeugen (nicht deinen persönlichen SSH-Schlüssel wiederverwenden):

```bash
ssh-keygen -t ed25519 -a 100 -C "dft-github-actions" -f ~/.ssh/dft_github_actions
```

Der private Schlüssel `~/.ssh/dft_github_actions` gehört **niemals ins Repo oder in einen Chat**. Für ein nicht-interaktives GitHub-Actions-Deployment muss dieser Schlüssel ohne interaktive Passphrase nutzbar sein. Er darf deshalb **nur im Secret-Speicher von GitHub** liegen; schütze die GitHub-Umgebung durch Freigaben und Zugriffsregeln. Den **öffentlichen** Schlüssel auf den VPS übertragen:

```bash
scp ~/.ssh/dft_github_actions.pub <ADMIN>@<STRATO-VPS>:/tmp/dft-github-actions.pub
```

Auf dem VPS als bestehender Admin in einem **aktuellen Checkout dieses Repos**:

```bash
git pull --ff-only origin main
sudo bash ./deploy/setup-github-actions.sh /tmp/dft-github-actions.pub
rm /tmp/dft-github-actions.pub
```

Das installiert den dedizierten Benutzer `dft-ci`, seinen **nur für Deploys gültigen** SSH-Zugang und einen festen root-eigenen Deploy-Einstiegspunkt. Es richtet ein separates Checkout unter `/var/lib/dft-ci/source` ein. Der bestehende VPS, die produktive Datenbank und hochgeladene Wagtail-Bilder werden nicht gelöscht. Das Setup startet **noch keinen Deploy**.

Sicherheitsmodell: Der Schlüssel bekommt via `authorized_keys` einen erzwungenen Befehl und darf weder interaktiv einloggen noch Tunnel öffnen. Das Root-Kommando akzeptiert ausschließlich eine 40-stellige Commit-SHA und überprüft, dass sie mit dem frisch geladenen `origin/main` identisch ist. Die root-ausgeführten Deploy-Helfer sind beim Setup fest installiert; spätere Änderungen an `deploy/deploy.sh` im Repo werden nicht ungeprüft als Root-Skript ausgeführt. GitHub-Repository-Schreibrechte und Actions-Freigaben bleiben sicherheitsrelevant.

## Host-Key-Fingerprint prüfen

**Vor** dem Eintragen eines SSH-Hostkeys als vertrauenswürdig dessen Fingerprint vergleichen.

Direkt auf dem VPS den echten Ed25519-Hostkey-Fingerprint ermitteln:

```bash
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Auf deinem Rechner (Port falls nötig anpassen):

```bash
ssh-keyscan -p 22 -t ed25519 <STRATO-VPS-IP-ODER-DNS> > dft_known_hosts
ssh-keygen -lf dft_known_hosts
```

Die Fingerprints müssen übereinstimmen. **Kein** `StrictHostKeyChecking=no` einsetzen. Der Hostname bzw. die IP muss vom GitHub-Runner auf dem richtigen SSH-Port direkt erreichbar sein (bei Cloudflare-Proxy im Zweifel VPS-IP verwenden).

## GitHub-Konfiguration

Im Repository `AllesVollRalfen/dacia-freunde-thueringen` unter **Settings → Environments** die Umgebung **`production`** anlegen. Wenn verfügbar, dort einen Required Reviewer und die Einschränkung auf den Branch `main` einrichten. Die Workflow-Datei verwendet `environment: production`.

Unter **Settings → Environments → production → Environment secrets** (alternativ Repository-Action-Secrets) folgende Secrets setzen:

| Secret | Wert |
| --- | --- |
| `DFT_DEPLOY_HOST` | DNS-Name oder IP des direkt per SSH erreichbaren STRATO-VPS |
| `DFT_DEPLOY_PRIVATE_KEY` | **Vollständiger privater** Inhalt der neu erzeugten Datei `dft_github_actions` |
| `DFT_DEPLOY_KNOWN_HOSTS` | Verifizierte Zeile(n) aus `dft_known_hosts` |
| `DFT_DEPLOY_PORT` | SSH-Port, standardmäßig `22` (optional) |

Wichtig: `known_hosts` muss zu Host **und** Port aus den Secrets passen. Bei Port ≠ 22 enthält das Format einen Eintrag der Form `[host]:port`. Geheimnisse nie ins Repository committen oder in Chat-Nachrichten kopieren.

## Per Klick deployen

Beim ersten Release mit Bildschutz auf einem vorhandenen VPS anschließend einmal die [Bildregeln für Nginx aktivieren](RUNBOOK.md#bildschutz-auf-dem-vps).

1. **Actions → DFT Production Deploy → Run workflow → main → Run workflow**.
2. Falls der GitHub-Umgebungsschutz es verlangt, den Job freigeben.
3. Der Job prüft Hostkey und SHA, ruft auf dem VPS das fest installierte Release-Skript auf und führt Smoke-Checks aus.
4. Nur wenn der Workflow grün ist, gilt der Deployment-Versuch als erfolgreich. Abschließend die Website im Browser prüfen: `https://dacia-freunde-thueringen.de`.

Falls `main` nach dem Klick einen neueren Commit bekommen hat, bricht der Server **sicher** ab, statt still einen veralteten Commit auszurollen. In dem Fall den Workflow neu von `main` starten.

## Pflege und Notfall

- Standardmäßig **kein automatisches Deployment beim Push**: Jeder Release bleibt eine bewusste Entscheidung.
- Die Release-Historie und `/srv/dft/previous` bleiben für einen Code-Rollback erhalten; Datenbankmigrationen werden dabei **nicht** zurückgerollt.
- Der eingegrenzte Deploy-Zugang darf nur aktualisierte `main`-Commits einspielen; trotzdem bedeutet ein kompromittiertes GitHub-Konto oder ein manipuliertes `main` potenziell kompromittierten Anwendungscode. Branch schützen, GitHub-2FA aktivieren, Environment-Freigaben setzen.
- Nach Änderungen an den root-eigenen Deployment-Helfern muss ein Administrator diese **bewusst** über das geprüfte Setup-Skript aktualisieren.
- SSH-Schlüssel bei Verdacht sofort in `/var/lib/dft-ci/.ssh/authorized_keys` sperren und GitHub-Secret widerrufen/ersetzen.
