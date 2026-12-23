# JUKEBÜX – Hinweise für Claude Code

Selbstgebaute Jukebox für zu Hause: ein Ubuntu-Gerät mit Touchscreen läuft im Chrome-Vollbild
und spielt Spotify, YouTube, Webradio, Emby und lokale Dateien über eine Bluetooth-Box. Gäste
wünschen sich Songs über die Fernbedienung im Browser (`http://<IP>:8000/remote`, auch Handy).
Privates Projekt von Lomi0n, Repo https://github.com/Lomi0n/jukebuex, Lizenz PolyForm Strict 1.0.0.

## Arbeitsweise

- Antworten auf Deutsch in Schweizer Schreibweise («ss» statt «ß», «ausser» statt «außer»).
  Kurz und konkret, Befehle in Codeblöcken zum Kopieren.
- Vor neuen Funktionen und Design-Änderungen erst kurz nachfragen oder eine Vorschau
  (Screenshots) zeigen, dann bauen. Bugs direkt beheben.
- Läuft nur auf Ubuntu-basierten Systemen (Ubuntu 24.04/26.04, AnduinOS, Zorin, Mint).
  Windows- und Ryoku-Fassung wurden bewusst verworfen.
- Kommentare und Oberflächentexte auf Deutsch. Jede Quelldatei beginnt mit
  `JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE).`

## Regeln (vom Besitzer so gewünscht)

- **Keine Schlüssel im Chat oder im Repo.** Spotify-Secret, YouTube- und Last.fm-Schlüssel stehen
  nur in `~/jukebox/backend/config.env` und werden im Einrichtungsassistenten eingegeben.
  `config.env`, `spotify_token.json` und andere Daten nie ausgeben, nie committen.
- **Nur Heimnetz.** Port 8000 nicht ins Internet freigeben.
- **Emby-Token** bleibt auf dem Server (`config.env`). Titel enthalten nur die Emby-ID; Medien laufen über
  `/api/emby/media` und nur ans Gerät selbst, Stöbern und Cover auch an die Fernbedienung.
- **Spotify-Zugriffstoken** bekommt nur das Gerät selbst (localhost), nie die Fernbedienung.
- **Wartungsmenü und Systembefehle** nur am Gerät (`is_local(request)`).
- **Sounds und Radiosender verwalten** nur über die Fernbedienung, nicht am Gerät.
- **Interne Doku** gehört in den Ordner `intern/` (per `.gitignore` ausgeschlossen). Was dort als
  intern beschrieben ist, nirgends öffentlich erwähnen, weder im README noch hier oder in Commit-Texten.
- Vor jeder Lieferung `VERSION` hochzählen. Release-Tags genau `vX.Y.Z` (ohne Punkt nach «v»).

## Wichtig: Repo und Installation sind getrennt

- Dieses Repo ist der Quellcode. Die laufende Jukebox liegt unter `~/jukebox` (vom Installer
  kopiert). Änderungen hier wirken erst nach Release + `jukebox-update` oder nach einer
  lokalen Installation (siehe «Testen»).
- Daten der laufenden Jukebox (`~/jukebox/backend/*.json`, `config.env`, `~/jukebox/sounds`)
  nicht anfassen. Vor riskanten Tests: `jukebox-update --backup`.

## Aufbau

```
install.sh                  Installation und Aktualisierung (--yes, --no-kiosk, --from, --update)
backend/main.py             FastAPI-Server: Zustand, WebSocket /ws, alle /api-Endpunkte
backend/host.py             Plattform-Schicht, wählt host_linux.py
backend/host_linux.py       Speicherorte und Systembefehle (Wartungsmenü, Neustart der Oberfläche)
backend/mixer.py            Automatische Mixe nach Genre (Deezer, optional Last.fm)
backend/emby.py             Emby: Anmeldung, Mediathek, Wiedergabe-Adressen, Weiterleitung
frontend/src/App.jsx        Oberfläche: Gerät (/), Fernbedienung (/remote), Handy-Ansicht, Tastenkürzel
frontend/src/jukebox.js     API, useJukebox-Hook (WebSocket), Skin/Hintergrund anwenden
frontend/src/*Engine.jsx    Wiedergabe: Spotify Web Playback SDK, YouTube IFrame, Audio (lokal/Radio), Emby (direkt oder HLS)
frontend/src/videoDock.js   Video-Fenster andocken (YouTube und Emby)
frontend/src/input.js       Erkennung Touch/Maus/Tastatur (Bildschirmtastatur nur bei Touch)
frontend/src/skins.css      Skins über CSS-Variablen (:root[data-skin="…"])
scripts/                    jukebox-kiosk, -restart, -stop, -update, -bluetooth, -check, -system
tools/build-release.sh      baut release/jukebux.tar.gz (Oberfläche fertig gebaut)
.github/workflows/release.yml   baut das Paket bei jedem Release und hängt es an
```

Grundsätze im Code: Admin-Funktionen nur lokal, Verwaltung nur über die Fernbedienung.
Warteschlange, Verlauf und «Jetzt läuft» sind auf je 10 Einträge begrenzt. Der Server ist
die einzige Wahrheit; das Gerät spielt ab und meldet die Position, die Fernbedienungen steuern.

## Testen

```bash
# Prüfen
python3 -m py_compile backend/*.py
for f in scripts/* install.sh tools/*.sh; do bash -n "$f"; done
cd frontend && npm ci && npm run build && cd ..

# Testserver mit eigenen Daten (stört die laufende Jukebox nicht, anderer Port)
python3 -m venv /tmp/jb-venv && /tmp/jb-venv/bin/pip install -q -r backend/requirements.txt
mkdir -p /tmp/jb-test && cp -r backend frontend VERSION /tmp/jb-test/
cd /tmp/jb-test/backend && HOME=/tmp/jb-home /tmp/jb-venv/bin/uvicorn main:app --port 8010

# Auf diesem Gerät installieren (ersetzt die laufende Version, Daten bleiben)
bash tools/build-release.sh && bash install.sh --update --from release/jukebux.tar.gz
sudo systemctl restart jukebox && jukebox-restart
```

`jukebox-check` zeigt auf einen Blick den Zustand von Server, Oberfläche, Ton und Bluetooth.

## Release

1. `VERSION` hochzählen, committen, pushen.
2. Release mit Tag `vX.Y.Z` auf GitHub anlegen (oder `git tag vX.Y.Z && git push origin vX.Y.Z`).
3. GitHub Actions hängt `jukebux.tar.gz`, `VERSION` und `install.sh` ans Release.
4. Die Jukeboxen holen es sonntags um 4 Uhr selbst oder sofort mit `jukebox-update`.
