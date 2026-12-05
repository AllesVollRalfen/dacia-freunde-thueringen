# Datenschutz: Freigabe und Prüfung vor Deployment

Stand: 2026-12-05. Die Datenschutzerklärung ist ein überarbeiteter Arbeitsstand.
Die nachstehenden betrieblichen Angaben sind vor Freigabe durch den Verantwortlichen zu verifizieren; Git allein belegt nicht den Live-Zustand.

- Hosting: STRATO als tatsächlicher VPS-Anbieter vom Nutzer bestätigt (2026-12-05); Anschrift anhand des STRATO-Impressums verifiziert. STRATO bezieht nach eigener FAQ die AVV bei Verträgen ab 18.07.2022 automatisch ein. Vertragsbeginn, Vertragspartner, konkrete Vertragsunterlagen, Rechenzentrumsstandort, Unterauftragsverarbeiter und etwaige Drittlandübermittlungen noch prüfen und dokumentieren.
- E-Mail: STRATO als Anbieter des Postfachs vom Nutzer bestätigt (2026-12-05); Datenschutzerklärung entsprechend ergänzt. Konkrete Vertragsunterlagen einschließlich AVV, ggf. Drittlandübermittlungen und tatsächliche Löschpraxis noch prüfen.
- Logs: Sieben Tage reguläre Aufbewahrung am 05.12.2026 festgelegt. Git-Konfiguration trennt Nginx-Logs und DFT-Journal, rotiert täglich und vermeidet URL-Parameter in regulären Zugriffslogs sowie doppelte Gunicorn-Zugriffsprotokolle. Vor Freigabe auf dem VPS installieren und Rotation, Journal-Pruning, mögliche weitere Protokolle sowie Altbestände in den bisherigen gemeinsamen Nginx-/Systemlogs prüfen. Keine globalen Protokolle pauschal löschen. Bei dokumentierten Sicherheitsvorfällen nur erforderliche Auszüge zweckgebunden und mit eigener Löschfrist sichern.
- Backups: 14 Tage reguläre Aufbewahrung am 05.12.2026 bestätigt; Git-Skript verwendet eine zeitgenaue Altersgrenze bei der Bereinigung nach erfolgreichem Backup. Aktiven Timer, erfolgreiche tägliche Ausführung, externe Kopien, Zugriffsschutz und Wiederherstellungs-/Löschprozess auf dem VPS prüfen.
- Öffentliche Seiten und Admin: Cookie-Namen, Laufzeiten, Zwecke, weitere Wagtail-Funktionen und Netzwerkverkehr in einer frischen Browsersitzung prüfen. Falls ausschließlich unbedingt erforderliche Cookies gesetzt werden, ist dafür kein Einwilligungsbanner nötig.
- CMS: alle veröffentlichten Rich-Text-Inhalte, Galerie und News auf externe Ressourcen, eingebettete Medien, Gästebuch/Registrierungsformulare und bisherige pauschale Foto-Einwilligungshinweise untersuchen. Nicht notwendige externe Einbettungen deaktivieren oder datenschutzkonform absichern, bevor sie geladen werden. Die neue Erklärung setzt kein aktives Gästebuch voraus.
- Social Media: tatsächliche Gruppen/Seiten, Plattformbetreiber, Insights, Verantwortlichkeiten nach Art. 26, Drittlandübermittlungen und Garantien nach Art. 44 ff. DSGVO konkretisieren. Bei aktiven Auftritten separate Datenschutzhinweise bereitstellen.
- Fotos/Videos: Entwurf der internen Fotoregeln, Aushang und Einwilligungsvorlage unter docs/datenschutz/ erstellt; Datenschutzerklärung und Veranstaltungsvorlage angepasst. Vor Freigabe durch Dirk Reuter organisatorisch bestätigen, tatsächliche Plattformen und Übermittlungsinformationen ergänzen, Team einweisen, Vorlagen einsetzen und Altbestände/Bildrechte prüfen. Keine ausgefüllten Formulare oder personenbezogenen Arbeitsunterlagen im öffentlichen Git speichern.
- Datenflüsse: ggf. weitere Dienstleister, automatisierte Entscheidungen, Daten aus Drittquellen und Informationspflichten nach Art. 14 DSGVO prüfen.
- Tests: Django-Tests, collectstatic mit ManifestStaticFilesStorage, visuelle Prüfung der Caveat-Schrift und Icons sowie Kontrolle der tatsächlichen Netzwerkanfragen auf allen Seitentypen. Erst danach bereitstellen und erneut prüfen.

Rechtsgrundlagen: https://eur-lex.europa.eu/eli/reg/2016/679/oj
https://www.gesetze-im-internet.de/ttdsg/__25.html
STRATO AVV: https://www.strato.de/agb/avv/
