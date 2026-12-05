# Datenschutz: Freigabe und Prüfung vor Deployment

Stand: 2026-12-05. Die Datenschutzerklärung ist ein überarbeiteter Arbeitsstand.
Die nachstehenden betrieblichen Angaben sind vor Freigabe durch den Verantwortlichen zu verifizieren; Git allein belegt nicht den Live-Zustand.

- Hosting: STRATO als tatsächlicher VPS-Anbieter vom Nutzer bestätigt (2026-12-05); Anschrift anhand des STRATO-Impressums verifiziert. STRATO bezieht nach eigener FAQ die AVV bei Verträgen ab 18.07.2022 automatisch ein. Vertragsbeginn, Vertragspartner, konkrete Vertragsunterlagen, Rechenzentrumsstandort, Unterauftragsverarbeiter und etwaige Drittlandübermittlungen noch prüfen und dokumentieren.
- E-Mail: STRATO als Anbieter des Postfachs vom Nutzer bestätigt (2026-12-05); Datenschutzerklärung entsprechend ergänzt. Konkrete Vertragsunterlagen einschließlich AVV, ggf. Drittlandübermittlungen und tatsächliche Löschpraxis noch prüfen.
- Logs: Nginx-Zugriffs-/Fehlerlogs, Gunicorn/systemd-Journal, ggf. weitere Protokolle prüfen. Ziel: regulär sieben Tage, soweit betrieblich vertretbar; tatsächliche Frist oder belastbare Kriterien dokumentieren. Keine Frist behaupten, bevor Rotation und Löschung getestet sind. URL-Parameter, insbesondere Suchbegriffe, nach Möglichkeit minimieren.
- Backups: aktiven Timer, tatsächliche Rotation, externe Kopien, Zugriffsschutz und Wiederherstellungs-/Löschprozess prüfen. Das Repository sieht 14 Tage für lokale Backups vor.
- Öffentliche Seiten und Admin: Cookie-Namen, Laufzeiten, Zwecke, weitere Wagtail-Funktionen und Netzwerkverkehr in einer frischen Browsersitzung prüfen. Falls ausschließlich unbedingt erforderliche Cookies gesetzt werden, ist dafür kein Einwilligungsbanner nötig.
- CMS: alle veröffentlichten Rich-Text-Inhalte, Galerie und News auf externe Ressourcen, eingebettete Medien, Gästebuch/Registrierungsformulare und bisherige pauschale Foto-Einwilligungshinweise untersuchen. Nicht notwendige externe Einbettungen deaktivieren oder datenschutzkonform absichern, bevor sie geladen werden. Die neue Erklärung setzt kein aktives Gästebuch voraus.
- Social Media: tatsächliche Gruppen/Seiten, Plattformbetreiber, Insights, Verantwortlichkeiten nach Art. 26, Drittlandübermittlungen und Garantien nach Art. 44 ff. DSGVO konkretisieren. Bei aktiven Auftritten separate Datenschutzhinweise bereitstellen.
- Fotos/Videos: Rechtsgrundlagen pro Aufnahme und Veröffentlichung, Informationen vor Ort, Einwilligung und Schutz Minderjähriger, Umgang mit Kennzeichen, Widerspruch und Löschprozess abstimmen. Teilnahme allein ist keine Einwilligung. Alte Veröffentlichungen und Bildrechte prüfen.
- Datenflüsse: ggf. weitere Dienstleister, automatisierte Entscheidungen, Daten aus Drittquellen und Informationspflichten nach Art. 14 DSGVO prüfen.
- Tests: Django-Tests, collectstatic mit ManifestStaticFilesStorage, visuelle Prüfung der Caveat-Schrift und Icons sowie Kontrolle der tatsächlichen Netzwerkanfragen auf allen Seitentypen. Erst danach bereitstellen und erneut prüfen.

Rechtsgrundlagen: https://eur-lex.europa.eu/eli/reg/2016/679/oj
https://www.gesetze-im-internet.de/ttdsg/__25.html
STRATO AVV: https://www.strato.de/agb/avv/
