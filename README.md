# JUKEBÜX

Eine Jukebox für zu Hause: ein Linux-Gerät mit Touchscreen oder Maus und Tastatur (z. B. ein Surface
oder ein alter Laptop) spielt Musik von **Spotify**, **YouTube**, **Webradio** und aus **lokalen Dateien** über eine
Bluetooth-Stereoanlage. Gäste wünschen sich Songs bequem vom Handy, PC oder Laptop aus über die
Fernbedienung im Browser.

- Vollbild-Oberfläche für den Touchscreen mit Warteschlange, Verlauf, Favoritenlisten und Soundboard
- Webradio als Lückenfüller: läuft, sobald die Warteschlange leer ist (Sender aus [radio-browser.info](https://www.radio-browser.info))
- Automatische Mixe nach Genre: jede Nacht neu aus dem, was hier läuft – mit Lieblingssongs und neuen Entdeckungen
  (Vorschläge über Deezer, optional Last.fm; abspielbar über YouTube oder Spotify)
- Skins: JUKEBÜX, Retro 50er, 80er Synthwave, Swiss Edition, Kritzelbuch und Kritzelbuch Nacht
  (Wahl im Wartungsmenü oder in der Einrichtung)
- Fernbedienung im Browser: `http://<IP-der-Jukebox>:8000/remote` – am PC wie auf dem Handy
  (eigene Handy-Ansicht mit Reitern unten)
- Bluetooth-Wächter, der die Stereoanlage verbunden hält
- Bedienung per Touch oder mit Maus und Tastatur (Tastenkürzel, Bildschirmtastatur nur bei Touch)
- Vollbild oder Fenster, umschaltbar im Wartungsmenü
- Bildschirmschoner, verstecktes Wartungsmenü, wöchentliche automatische Wartung mit Updates
- Einrichtungsassistent beim ersten Start – am Gerät oder am PC

## Voraussetzungen

| | |
|---|---|
| System | Ubuntu 24.04 oder 26.04 Desktop (x86_64), auch Ableger wie AnduinOS, Zorin OS oder Linux Mint – oder [Ryoku](https://ryoku.dev) auf Arch Linux (eigenes Skript, siehe unten) |
| Spotify | Spotify-**Premium**-Konto und eine eigene, kostenlose Spotify-Entwickler-App (der Assistent erklärt die Schritte) |
| YouTube | kostenloser API-Schlüssel von Google (optional) |
| Last.fm | kostenloser API-Schlüssel für treffsicherere Mixe (optional) |
| Lautsprecher | Bluetooth-Stereoanlage oder -Box (optional) |

Spotify spielt nur in Google Chrome. Das Installationsskript richtet Chrome selbst ein.

## Installation

Im Terminal der Jukebox als **normaler Benutzer** (nicht mit `sudo`):

```bash
wget https://raw.githubusercontent.com/Lomi0n/jukebuex/main/install.sh
bash install.sh
```

Das Skript fragt zwei Dinge (Vollbild-Start, automatische Anmeldung) und erledigt dann den Rest:
Pakete, Google Chrome, Python-Umgebung, Server-Dienst, Bluetooth-Wächter und Wartung.
Für einige Schritte braucht es das sudo-Passwort.

Ist bereits eine JUKEBÜX installiert, wird sie aktualisiert. Einstellungen, Favoriten, Sounds
und die Spotify-Anmeldung bleiben dabei erhalten, vorher wird eine Sicherung erstellt.

### Ryoku (Arch Linux)

Für [Ryoku](https://ryoku.dev) auf Arch Linux (Hyprland oder niri) gibt es ein eigenes Skript.
Im Terminal der Ryoku-Oberfläche als **normaler Benutzer**:

```bash
curl -fLO https://raw.githubusercontent.com/Lomi0n/jukebuex/main/install-ryoku.sh
bash install-ryoku.sh
```

Unterschiede zu Ubuntu:

- Google Chrome kommt aus dem AUR.
- Die Oberfläche startet als Benutzerdienst mit der Sitzung (`jukebox-kiosk.service`) und hält
  den Bildschirm wach, solange sie läuft.
- Die automatische Anmeldung wird für SDDM, greetd, GDM und LightDM eingerichtet.
- Läuft eine Firewall (firewalld oder ufw), wird Port 8000 für die Fernbedienungen geöffnet.
- **Systemupdates macht die Sonntagswartung hier nicht** (Arch ist ein Rolling Release), sondern
  du von Hand mit `ryoku update`. Die JUKEBÜX selbst aktualisiert sich weiterhin automatisch.

Klappt etwas nicht, zeigt `jukebox-check` auf einen Blick, was auf dem Gerät läuft.

## Einrichtung beim ersten Start

Nach der Installation erscheint auf dem Bildschirm der **Einrichtungsassistent**:

1. Name der Jukebox
2. Spotify-App anlegen (Client ID und Secret)
3. Bei Spotify anmelden (nur direkt am Jukebox-Bildschirm möglich)
4. YouTube-API-Schlüssel (und optional Last.fm-Schlüssel für die Mixe)
5. Bluetooth-Lautsprecher suchen und koppeln
6. Ordner für lokale Musik

Schlüssel auf dem Touchscreen abzutippen ist mühsam. Bequemer geht es am PC: Dort im Browser
`http://<IP-der-Jukebox>:8000/setup` öffnen und den 6-stelligen Code eingeben, der auf dem
Jukebox-Bildschirm steht. Beide Bildschirme zeigen dieselben Schritte.

Später ändern: auf der Jukebox das Logo oben links **2 Sekunden gedrückt halten** und im
Wartungsmenü **Einrichtung erneut starten** wählen.

## Bedienung

| Was | Wo |
|---|---|
| Jukebox | Vollbild auf dem Gerät |
| Fernbedienung | `http://<IP>:8000/remote` von jedem PC oder Handy im selben Netz |
| Sounds hochladen | nur über die Fernbedienung (nicht am Gerät selbst) |
| Radiosender suchen/hinzufügen | nur über die Fernbedienung, abspielen auch am Gerät |
| Wartungsmenü | Logo oben links 2 Sekunden gedrückt halten, Rechtsklick aufs Logo oder F2 |
| Lokale Musik | MP3/FLAC in `~/Musik/Jukebox` (bzw. `~/Music/Jukebox`) |

Tastenkürzel am Gerät und an der Fernbedienung am PC:

| Taste | Wirkung |
|---|---|
| Leertaste | Play/Pause |
| Pfeil links / rechts | Zurück / Weiter |
| Pfeil hoch / runter | Lautstärke |
| `/` | Suche öffnen |
| Esc | Dialog schliessen |
| F2 | Wartungsmenü (nur am Gerät) |

Das Mausrad über dem Lautstärkeregler ändert die Lautstärke.

Befehle im Terminal (auch per SSH):

```bash
jukebox-restart          # Oberfläche neu starten (Vollbild oder Fenster)
jukebox-stop             # Oberfläche beenden, Server läuft weiter
jukebox-update           # Sicherung + Updates (System, JUKEBÜX, Python) + Neustart
jukebox-update --backup  # nur Sicherung
jukebox-check            # zeigt, was auf dem Gerät läuft (Fehlersuche)
journalctl -u jukebox -n 50                    # Protokoll des Servers
systemctl --user status jukebox-bluetooth      # Bluetooth-Wächter
```

## Updates

Jeden Sonntag um 4 Uhr erstellt die Jukebox eine Sicherung, spielt System-Updates ein, holt
eine neue JUKEBÜX-Version von GitHub (falls vorhanden) und startet neu. Das Ergebnis steht im
Wartungsmenü. Unter Ryoku entfallen die System-Updates (von Hand mit `ryoku update`).

## Sicherheit

- Schlüssel und persönliche Daten liegen nur auf dem Gerät und sind per `.gitignore` vom
  Repository ausgeschlossen. Sie gehören nie auf GitHub.
- Die JUKEBÜX ist für das **Heimnetz** gedacht. Port 8000 nicht im Router freigeben.
- Das Spotify-Zugriffstoken bekommt nur das Gerät selbst, nie die Fernbedienung.
- Die Einrichtung am PC ist nur mit dem Code möglich, den der Jukebox-Bildschirm anzeigt.
  Nach Abschluss ist sie gesperrt, bis sie am Gerät wieder geöffnet wird.
- Der Server darf per sudo nur genau festgelegte Befehle ausführen (`/etc/sudoers.d/jukebox`).

## Deinstallieren

```bash
sudo systemctl disable --now jukebox
systemctl --user disable --now jukebox-bluetooth jukebox-update.timer
sudo rm /etc/systemd/system/jukebox.service /etc/sudoers.d/jukebox
rm -f ~/.config/systemd/user/jukebox-* ~/.config/autostart/jukebox-kiosk.desktop \
      ~/.local/share/applications/jukebox.desktop ~/.local/bin/jukebox-*
rm -rf ~/jukebox ~/.config/jukebox-chrome     # löscht auch Einstellungen und Favoriten!
```

Die automatische Anmeldung wird unter Einstellungen → Benutzer wieder ausgeschaltet.
Unter Ryoku zusätzlich: `systemctl --user disable jukebox-kiosk`, die mit «JUKEBÜX» markierte Zeile
in `~/.config/hypr/hyprland.conf` bzw. `~/.config/niri/config.kdl` löschen und die Datei
`/etc/sddm.conf.d/90-jukebox-autologin.conf` bzw. den Abschnitt `[initial_session]` in
`/etc/greetd/config.toml` entfernen.

## Lizenz

Copyright (c) 2026 Lomi0n. Ab Version 1.2.1 gilt die
[PolyForm Strict License 1.0.0](LICENSE) – kurz zusammengefasst (massgebend ist der Lizenztext):

- **Erlaubt:** die JUKEBÜX für private, nicht-kommerzielle Zwecke installieren und nutzen.
- **Nicht erlaubt:** den Code verändern, darauf aufbauen, ihn kopieren und weitergeben
  (auch nicht als Fork oder eigene Version) oder ihn kommerziell nutzen.
- Andere Nutzungen nur mit schriftlicher Erlaubnis des Urhebers – bitte über GitHub anfragen.

Versionen bis und mit 1.2.0 wurden unter der MIT-Lizenz veröffentlicht; für diese Versionen gilt sie weiter.
Eingebundene Bibliotheken (z. B. React, FastAPI) stehen unter ihren eigenen Lizenzen.
Spotify, YouTube, Deezer und Last.fm sind Marken ihrer jeweiligen Inhaber.
Die JUKEBÜX nutzt deren offizielle Schnittstellen und steht in keiner Verbindung zu ihnen.
