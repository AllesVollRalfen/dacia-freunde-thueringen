# Bilder der Dacia Freunde Thüringen austauschen

## Ein Bild ändern

1. Im Adminbereich **Einstellungen → Website-Bilder** öffnen.
2. Beim gewünschten Feld ein Bild aus der Bildbibliothek auswählen oder ein neues hochladen. Für Fotos und die Karte eine kurze, aussagekräftige Bildbeschreibung hinterlegen. Fehlt die Beschreibung, verwendet die Website den Bildtitel als Alternativtext.
3. **Speichern** anklicken. Die Änderung gilt sofort für alle Seiten, die dieses Feld verwenden.

Wenn der Menüpunkt fehlt, kann ein Admin die Berechtigungen der Benutzergruppe für die Website-Bilder und die Bildbibliothek prüfen.

## Wo erscheint welches Bild?

| Bereich | Felder und Verwendung |
| --- | --- |
| Logo und Browser-Symbol | Das Hauptlogo steht in der Navigation. Für das Favicon im Browser eignet sich ein quadratisches Bild mit mindestens 64 × 64 Pixeln. |
| Kopfbereich und Unterseiten | Das breite Titelbild erscheint auf allen Seiten. Das Hauptmotiv am besten rechts platzieren, damit der Text links lesbar bleibt. Die Wasserzeichen im Kopfbereich und neben den Seitentiteln sind getrennt wählbar. |
| Startseite | Das Foto bei „Wer wir sind“, der Hintergrund des Countdowns und das Wasserzeichen im Zitat lassen sich einzeln ändern. Der Countdown erscheint nur, wenn ein Treffen ansteht. |
| Fußzeile | Für den dunklen Hintergrund lässt sich ein eigenes Logo wählen. Die Grafik rechts ersetzt die Thüringen-Karte, die auf schmalen Bildschirmen ausgeblendet ist. |

## Zurücksetzen und Varianten

Die Bildauswahl im jeweiligen Feld entfernen und speichern. Die Datei bleibt in der Bildbibliothek.

- Fußzeilenlogo und Wasserzeichen übernehmen das Hauptlogo, solange dort keine eigenen Bilder ausgewählt sind. Für ein helles Fußzeilenlogo auf dunklem Hintergrund kann eine eigene Variante sinnvoll sein.
- Sind alle Felder leer, erscheinen die ursprünglichen Bilder der Website.
- Um ein Motiv nur an einer Stelle zu ändern, dafür ein neues Bild auswählen. Eine Datei direkt in der Bildbibliothek zu ersetzen kann mehrere Seiten betreffen.

## Bilder einzelner Beiträge

Fotos von Treffen, News, Teammitgliedern und der Galerie weiterhin unter **Seiten** beim jeweiligen Eintrag bearbeiten und veröffentlichen. Das Bild eines Treffens ist unabhängig vom Countdown-Hintergrund auf der Startseite. Die Galerie-Highlights auf der Startseite zeigen die ersten sieben Bilder der Galerie.

## Was Besucher speichern können

Die Galerie zeigt Ausschnitte von 600 × 420 Pixeln, die Startseite Galerieausschnitte von 800 × 500 Pixeln. Auf der Detailseite eines Treffens passt das Bild ohne Beschnitt in 1600 × 1200 Pixel. Kleine Bilder können dabei ihre ursprüngliche Auflösung behalten.

Das Bildmenü, das Ziehen von Bildern und das lange Drücken werden auf öffentlichen Seiten in unterstützten Browsern eingeschränkt. Bei verlinkten Bildern bleibt das Linkmenü verfügbar. Die sichtbaren Webbilder können weiterhin kopiert oder per Screenshot gespeichert werden. Veröffentliche deshalb nur Fotos, die öffentlich sichtbar sein dürfen.

Nach Aktivierung der [Nginx-Regeln](../deploy/RUNBOOK.md#bildschutz-auf-dem-vps) bleiben hochgeladene Originale und Wagtails Kopien in Originalgröße unter ihren Medienadressen gesperrt. Berechtigte Redakteure können in der Bildbibliothek das Bild bearbeiten und dort den Dateinamen für die Vorschau in voller Größe anklicken. Bereits gespeicherte Dateien und die statischen Ersatzmotive im öffentlichen Repository sind davon ausgenommen.
