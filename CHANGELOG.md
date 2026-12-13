# Changelog

## 1.5 — 2026-12-13

- Schalter-Karte ohne Hitze-Warnung: das Panel bleibt ruhig, der Hinweis steht im README.
- Ruhezustand ohne Passwort jetzt auch ohne Klon per Einzeiler: `curl -fsSL …/scripts/sleep-sudoers.sh | sudo bash` (Entfernen mit `… | sudo bash -s -- remove`).

## 1.4 — 2026-12-13

- Schalter „Zugeklappt wach bleiben" ganz oben im Panel und im Rechtsklick-Menü: schaltet den System-Ruhezustand per Klick aus und ein (`pmset -a disablesleep 1/0`). Zustand live aus `pmset -g` (beim Start, beim Öffnen, nach dem Aufwachen, jede Minute); solange der Ruhezustand aus ist, zeigen Kopfzeile und Icon-Tooltip das an und die Karte erinnert an die Hitze im Rucksack. Das Panel bleibt während des Passwortdialogs offen.
- Panel springt beim Öffnen nicht mehr: Fenster-Modus und Höhe stehen ab dem ersten Bild fest (vorher statisch → interaktiv → ScrollView), die Top-Apps vom letzten Öffnen bleiben stehen statt „Wird ermittelt …".
- Umschalten über den Passwortdialog von macOS; optional ohne Passwort per `sudo scripts/sleep-sudoers.sh` (sudoers-Regel nur für genau diese zwei Befehle, mit `visudo` geprüft).
- Neuer Messwert **Verbrauch Mac** in Watt (Akku-Details, `--dump`); bei Ruhezustand aus steht er direkt im Schalter („zieht 13 W“).
- Test-Flag `--selftest` (Parser und Befehlsbau), läuft in der CI; `--dump` zeigt den Ruhezustand.

## 1.3 — 2026-10-23

- Pegli spricht Englisch: Oberfläche auf Deutsch oder Englisch je nach Systemsprache (auch pro App einstellbar), Zahlen im passenden Format.
- README auf Englisch als Hauptseite, deutsche Fassung in `README.de.md`; Preview-Bilder in beiden Sprachen.

## 1.2 — 2026-10-23

- Halb so viel CPU: ≈ 0,6 % statt ≈ 1,3 % (gemessen über 5 min, M1). Das Menüleisten-Icon wird nur noch neu gezeichnet, wenn sich ein Balken sichtbar ändert, und die CPU-Last fürs Icon ist geglättet — ruhigeres Icon, das Panel zeigt weiter exakte Werte.
- `scripts/measure.sh`: misst Durchschnitts-CPU, Speicher-Footprint und Energiebedarf des laufenden Pegli.

## 1.1 — 2026-10-20

- Umbenannt von „Pegel" in **Pegli** (Bundle-ID `local.hanno.pegli`, LaunchAgent, Log, Repo).
- Open Source auf GitHub unter MIT-Lizenz, README auf Deutsch und Englisch mit neuer Preview.
- Installer per Einzeiler (`install.sh`): lädt das Release, prüft SHA-256, installiert samt Autostart.
- GitHub Actions: CI-Build mit `--dump`, Release-Workflow baut ZIP + `SHA256SUMS` bei jedem Tag.

## 1.0 — 2026-10-20

- Menüleisten-Icon mit CPU/MEM/HD-Balken, Panel als NSPopover.
- Bereiche Akku, Prozessor, Speicher (inkl. Speicherdruck, Swap), Laufwerke (inkl. externer Volumes, I/O), Netzwerk, Temperatur (thermischer Zustand), Uptime, Eigenlast.
- Aufklappbare Details je Bereich, Top-5-Apps nach CPU und Speicher mit App-Icons und Gruppierung wie in der Aktivitätsanzeige.
- Design: Karten mit Akzentfarbe je Bereich, Ringe, weiche Verlaufsgraphen, kompakte Schrift; hell und dunkel.
- Pin, Zahnrad-Menü (Intervall, Autostart, Beenden), Esc, Rechtsklick-Menü.
- Autostart per LaunchAgent mit Neustart nach Absturz; Skripte für Build, Installation, Deinstallation, Export.
- Test-Flags `--dump` und `--render`.
