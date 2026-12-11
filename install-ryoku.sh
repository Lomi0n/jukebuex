#!/bin/bash
# JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE).
# =====================================================================
#  JUKEBÜX – Installation und Aktualisierung für Ryoku (Arch Linux)
#
#  Neu installieren (als normaler Benutzer, NICHT mit sudo), am besten
#  direkt auf dem Gerät in einem Terminal der Ryoku-Oberfläche:
#    curl -fLO https://raw.githubusercontent.com/Lomi0n/jukebuex/main/install-ryoku.sh
#    bash install-ryoku.sh
#
#  Optionen:
#    --yes            keine Rückfragen (Kiosk + automatische Anmeldung = ja)
#    --no-kiosk       nur Server, Bedienung über den Browser
#    --from DATEI     aus einer heruntergeladenen jukebux.tar.gz installieren
#    --update         nur Programmdateien erneuern (ohne sudo; nutzt jukebox-update)
#
#  Für Ubuntu gibt es install.sh. Schlüssel (Spotify, YouTube) werden NICHT hier
#  abgefragt, sondern beim ersten Start im Einrichtungsassistenten.
# =====================================================================

set -euo pipefail

# GitHub-Repository der JUKEBÜX (Konto/Name)
REPO="${JUKEBUX_REPO:-Lomi0n/jukebuex}"

JB="$HOME/jukebox"
BIN="$HOME/.local/bin"
UNITS="$HOME/.config/systemd/user"
CONFIG="$JB/backend/config.env"
PLATFORM=ryoku

YES=0; KIOSK=""; AUTOLOGIN=""; FROM=""; UPDATE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) YES=1 ;;
    --no-kiosk) KIOSK=0; AUTOLOGIN=0 ;;
    --from) FROM="$2"; shift ;;
    --update) UPDATE=1; YES=1 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "Unbekannte Option: $1"; exit 1 ;;
  esac
  shift
done

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
say()  { echo; bold "== $*"; }
ok()   { echo "   ✔ $*"; }
warn() { echo "   ⚠ $*"; }
die()  { echo; echo "   ✖ $*"; exit 1; }

# Frage mit Vorgabe J/N – liest von der Tastatur, auch wenn das Skript per Pipe läuft
ask() {
  local question="$1" default="$2" answer=""
  if [ "$YES" = 1 ] || [ ! -r /dev/tty ]; then echo "$default"; return; fi
  local hint="[J/n]"; [ "$default" = 0 ] && hint="[j/N]"
  read -r -p "   $question $hint " answer < /dev/tty || true
  case "$answer" in
    j|J|ja|Ja|y|Y) echo 1 ;;
    n|N|nein|Nein) echo 0 ;;
    *) echo "$default" ;;
  esac
}

# Eine Zeile in eine Datei schreiben, falls sie dort noch fehlt
add_line() {
  local file="$1" line="$2"
  grep -qxF "$line" "$file" 2> /dev/null || printf '\n%s\n' "$line" >> "$file"
}

# Eigene IP im Heimnetz
own_ip() {
  { ip -4 route get 192.0.2.1 2> /dev/null || hostname -i 2> /dev/null || true; } \
    | sed -n 's/.* src \([0-9.]*\).*/\1/p; t; s/^\([0-9.]*\).*/\1/p' | grep -v '^127\.' | head -1 || true
}

# ---------------------------------------------------------------------
# Prüfungen
# ---------------------------------------------------------------------
[ "$(id -u)" -eq 0 ] && die "Bitte OHNE sudo als normaler Benutzer ausführen (z. B. bash install-ryoku.sh)."

if [ "$UPDATE" = 0 ]; then
  echo
  bold "JUKEBÜX – Installation für Ryoku (Arch Linux)"
  . /etc/os-release 2>/dev/null || true
  if command -v apt-get > /dev/null; then
    die "Das ist ein Ubuntu-/Debian-System – bitte install.sh verwenden."
  elif ! command -v pacman > /dev/null || ! { [ "${ID:-}" = arch ] || echo " ${ID_LIKE:-} " | grep -q " arch "; }; then
    warn "Dieses Skript ist für Ryoku auf Arch Linux gebaut – hier läuft ${PRETTY_NAME:-ein unbekanntes System}."
    [ "$(ask 'Trotzdem fortfahren?' 0)" = 1 ] || exit 1
  elif command -v ryoku > /dev/null; then
    ok "Ryoku auf ${PRETTY_NAME:-Arch Linux} erkannt"
  else
    warn "${PRETTY_NAME:-Arch Linux} erkannt, aber kein Ryoku (Befehl «ryoku» fehlt)."
    [ "$(ask 'Trotzdem fortfahren?' 1)" = 1 ] || exit 1
  fi
  if [ -f "$JB/backend/main.py" ]; then
    echo "   Bestehende JUKEBÜX gefunden – sie wird aktualisiert. Einstellungen, Favoriten,"
    echo "   Sounds und Spotify-Anmeldung bleiben erhalten (vorher wird eine Sicherung erstellt)."
  fi
  echo
  [ -z "$KIOSK" ] && KIOSK="$(ask 'Jukebox nach dem Hochfahren automatisch im Vollbild starten (Kiosk)?' 1)"
  if [ "$KIOSK" = 1 ] && [ -z "$AUTOLOGIN" ]; then
    AUTOLOGIN="$(ask "Benutzer $(whoami) automatisch anmelden (ohne Passwort beim Start)?" 1)"
  fi
  AUTOLOGIN="${AUTOLOGIN:-0}"
  echo
  echo "   Für einige Schritte wird das sudo-Passwort benötigt."
  sudo -v || die "Ohne sudo-Rechte geht es nicht."
fi

# ---------------------------------------------------------------------
# 1. Systempakete
# ---------------------------------------------------------------------
if [ "$UPDATE" = 0 ]; then
  say "1/8 Systempakete installieren"
  # Nur fehlende Pakete nachinstallieren – KEIN Systemupdate. Das macht man unter Ryoku
  # selbst mit «ryoku update»; scheitert es (z. B. an lib32-Paketen), darf das die JUKEBÜX nicht blockieren.
  PKGS=(python python-pip curl ca-certificates iproute2 bluez bluez-utils libpulse xdg-user-dirs base-devel git)
  mapfile -t MISSING < <(pacman -T "${PKGS[@]}" 2> /dev/null || true)
  if [ "${#MISSING[@]}" -eq 0 ]; then
    ok "Alle nötigen Pakete sind schon installiert"
  elif sudo pacman -S --needed --noconfirm "${MISSING[@]}"; then
    ok "Nachinstalliert: ${MISSING[*]}"
  else
    echo
    warn "Diese Pakete liessen sich nicht installieren: ${MISSING[*]}"
    warn "Meist sind die Paketlisten veraltet. Bitte zuerst das System aktualisieren:"
    warn "  ryoku update    (oder: sudo pacman -Syu)"
    die "Danach install-ryoku.sh noch einmal starten."
  fi
  command -v pactl > /dev/null || warn "pactl fehlt – der Lautsprecher wird nicht automatisch als Ausgang gewählt"
  sudo systemctl enable --now bluetooth.service > /dev/null 2>&1 && ok "Bluetooth eingeschaltet" \
    || warn "Bluetooth-Dienst liess sich nicht starten"
  ok "Grundpakete vorhanden"

  if [ "$KIOSK" = 1 ]; then
    if command -v google-chrome-stable > /dev/null || command -v google-chrome > /dev/null; then
      ok "Google Chrome ist installiert"
    elif [ "$(uname -m)" = x86_64 ]; then
      echo "   Google Chrome wird aus dem AUR installiert (für die Spotify-Wiedergabe nötig) …"
      AUR_HELPER="$(command -v paru || command -v yay || true)"
      if [ -n "$AUR_HELPER" ]; then
        "$AUR_HELPER" -S --needed --noconfirm google-chrome
      else
        AUR_TMP="$(mktemp -d)"
        git clone -q --depth 1 https://aur.archlinux.org/google-chrome.git "$AUR_TMP/google-chrome"
        ( cd "$AUR_TMP/google-chrome" && makepkg -si --noconfirm --needed )
        rm -rf "$AUR_TMP"
      fi
      command -v google-chrome-stable > /dev/null || die "Google Chrome konnte nicht installiert werden."
      ok "Google Chrome installiert (Updates mit «ryoku update» bzw. dem AUR-Helfer)"
    else
      warn "Google Chrome gibt es nicht für $(uname -m). Es wird Chromium verwendet –"
      warn "Spotify kann darin nicht abspielen (fehlender Kopierschutz-Baustein). YouTube und lokale Musik gehen."
      command -v chromium > /dev/null || sudo pacman -S --needed --noconfirm chromium || true
    fi
  fi
fi

# ---------------------------------------------------------------------
# 2. Programm herunterladen
# ---------------------------------------------------------------------
say "2/8 JUKEBÜX herunterladen"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
if [ -n "$FROM" ]; then
  [ -f "$FROM" ] || die "Datei nicht gefunden: $FROM"
  cp "$FROM" "$WORK/jukebux.tar.gz"
  ok "Verwende $FROM"
else
  URL="https://github.com/$REPO/releases/latest/download/jukebux.tar.gz"
  curl -fSL --progress-bar -o "$WORK/jukebux.tar.gz" "$URL" || die "Download fehlgeschlagen: $URL"
fi
tar -xzf "$WORK/jukebux.tar.gz" -C "$WORK"
SRC="$WORK/jukebux"
[ -f "$SRC/backend/main.py" ] && [ -f "$SRC/backend/host.py" ] && [ -f "$SRC/frontend/dist/index.html" ] \
  && [ -f "$SRC/install-ryoku.sh" ] || die "Das Paket ist unvollständig (oder zu alt für Ryoku)."
NEW_VERSION="$(cat "$SRC/VERSION" 2>/dev/null || echo '?')"
OLD_VERSION="$(cat "$JB/VERSION" 2>/dev/null || echo '')"
ok "Version $NEW_VERSION${OLD_VERSION:+ (bisher $OLD_VERSION)}"

# ---------------------------------------------------------------------
# 3. Sicherung einer bestehenden Installation
# ---------------------------------------------------------------------
if [ -f "$JB/backend/main.py" ] && [ "$UPDATE" = 0 ]; then
  say "3/8 Sicherung der bestehenden Installation"
  mkdir -p "$HOME/jukebox-backups" && chmod 700 "$HOME/jukebox-backups"
  ARCHIVE="$HOME/jukebox-backups/jukebox-vor-installation-$(date +%Y%m%d-%H%M%S).tar.gz"
  tar -czf "$ARCHIVE" -C "$HOME" --exclude='jukebox/backend/.venv' --exclude='jukebox/frontend/node_modules' \
    --exclude='jukebox/backend/__pycache__' jukebox 2>/dev/null || true
  chmod 600 "$ARCHIVE"
  ok "$ARCHIVE"
else
  [ "$UPDATE" = 0 ] && { say "3/8 Sicherung"; ok "Neuinstallation – nichts zu sichern"; }
fi

# ---------------------------------------------------------------------
# 4. Dateien kopieren (Einstellungen und Daten bleiben unberührt)
# ---------------------------------------------------------------------
say "4/8 Programmdateien einspielen"
mkdir -p "$JB/backend" "$JB/frontend" "$JB/sounds" "$JB/system" "$BIN" "$UNITS"
install -m 644 "$SRC/backend/"*.py "$SRC/backend/requirements.txt" "$JB/backend/"
rm -rf "$JB/frontend/dist.new"
cp -r "$SRC/frontend/dist" "$JB/frontend/dist.new"
rm -rf "$JB/frontend/dist"
mv "$JB/frontend/dist.new" "$JB/frontend/dist"
install -m 644 "$SRC/VERSION" "$JB/VERSION"
[ -f "$SRC/LICENSE" ] && install -m 644 "$SRC/LICENSE" "$JB/LICENSE"
install -m 755 "$SRC/install-ryoku.sh" "$JB/system/install-ryoku.sh"
for script in jukebox-bluetooth jukebox-update jukebox-kiosk jukebox-restart jukebox-stop jukebox-check; do
  install -m 755 "$SRC/scripts/$script" "$BIN/$script"
done
ok "Programm in $JB"

# Einstellungen anlegen (Schlüssel folgen im Einrichtungsassistenten)
if [ ! -f "$CONFIG" ]; then
  MUSIC_BASE="$(xdg-user-dir MUSIC 2>/dev/null || true)"
  [ -z "$MUSIC_BASE" ] || [ "$MUSIC_BASE" = "$HOME" ] && MUSIC_BASE="$HOME/Musik"
  cat > "$CONFIG" <<EOF
# JUKEBÜX-Einstellungen – wird vom Einrichtungsassistenten gepflegt.
# Enthält Schlüssel: nicht weitergeben und nicht auf GitHub hochladen!
MUSIC_DIR="$MUSIC_BASE/Jukebox"
EOF
  ok "Einstellungen angelegt (Musikordner: $MUSIC_BASE/Jukebox)"
fi
chmod 600 "$CONFIG"
# Woher die automatische Wartung neue Versionen holt – und dass dies eine Ryoku-Jukebox ist
sed -i '/^JUKEBUX_REPO=/d; /^JUKEBOX_PLATFORM=/d' "$CONFIG"
echo "JUKEBUX_REPO=\"$REPO\"" >> "$CONFIG"
echo "JUKEBOX_PLATFORM=\"$PLATFORM\"" >> "$CONFIG"
MUSIC_DIR="$(sed -n 's/^MUSIC_DIR=//p' "$CONFIG" | tr -d '"' | tail -1)"
mkdir -p "${MUSIC_DIR:-$HOME/Musik/Jukebox}"

# ---------------------------------------------------------------------
# 5. Python-Umgebung
# ---------------------------------------------------------------------
say "5/8 Python-Pakete"
[ -x "$JB/backend/.venv/bin/python" ] || python3 -m venv "$JB/backend/.venv"
"$JB/backend/.venv/bin/pip" install -q --upgrade pip
"$JB/backend/.venv/bin/pip" install -q -r "$JB/backend/requirements.txt"
ok "Python-Pakete installiert"

if [ "$UPDATE" = 1 ]; then
  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user restart jukebox-bluetooth.service 2>/dev/null || true
  echo
  ok "Programmdateien auf Version $NEW_VERSION aktualisiert"
  exit 0
fi

# ---------------------------------------------------------------------
# 6. Dienste
# ---------------------------------------------------------------------
say "6/8 Dienste einrichten"
sudo tee /etc/systemd/system/jukebox.service > /dev/null <<EOF
[Unit]
Description=JUKEBÜX Server
After=network-online.target
Wants=network-online.target

[Service]
User=$(whoami)
WorkingDirectory=$JB/backend
ExecStart=$JB/backend/.venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000 --timeout-graceful-shutdown 5
Restart=always
RestartSec=3
TimeoutStopSec=15

[Install]
WantedBy=multi-user.target
EOF
ok "Server-Dienst (jukebox.service)"

# Wartungsmenü und automatische Wartung dürfen nur das Hilfsskript ohne Passwort ausführen.
sudo install -m 755 -o root -g root "$SRC/scripts/jukebox-system" /usr/local/sbin/jukebox-system
TMP_SUDOERS="$(mktemp)"
cat > "$TMP_SUDOERS" <<EOF
# JUKEBÜX: Wartungsmenü und automatische Wartung (siehe /usr/local/sbin/jukebox-system)
$(whoami) ALL=(root) NOPASSWD: /usr/local/sbin/jukebox-system
EOF
VISUDO="$(command -v visudo || true)"
sudo mkdir -p /etc/sudoers.d
if [ -n "$VISUDO" ] && sudo "$VISUDO" -cf "$TMP_SUDOERS" > /dev/null 2>&1; then
  sudo install -m 440 -o root -g root "$TMP_SUDOERS" /etc/sudoers.d/jukebox
  # Unter Arch ist /etc/sudoers.d je nach Vorlage nicht eingebunden
  if ! sudo grep -qE '^[@#]includedir[[:space:]]+/etc/sudoers.d' /etc/sudoers; then
    warn "/etc/sudoers bindet /etc/sudoers.d nicht ein – Wartungsmenü kann nicht neu starten"
    warn "Beheben mit: sudo visudo  →  Zeile «@includedir /etc/sudoers.d» ergänzen"
  else
    ok "Rechte für Wartungsmenü (/etc/sudoers.d/jukebox)"
  fi
else
  warn "Fehler in der sudo-Regel – Wartungsmenü kann nicht neu starten"
fi
rm -f "$TMP_SUDOERS"

# Port 8000 für die Fernbedienungen öffnen, falls eine Firewall läuft
if command -v firewall-cmd > /dev/null && sudo firewall-cmd --state > /dev/null 2>&1; then
  sudo firewall-cmd --permanent --add-port=8000/tcp > /dev/null && sudo firewall-cmd --reload > /dev/null \
    && ok "Firewall (firewalld): Port 8000 für die Fernbedienung offen"
elif command -v ufw > /dev/null && sudo ufw status 2>/dev/null | grep -q "Status: active"; then
  sudo ufw allow 8000/tcp > /dev/null && ok "Firewall (ufw): Port 8000 für die Fernbedienung offen"
else
  ok "Keine aktive Firewall gefunden – Port 8000 ist erreichbar"
fi

cat > "$UNITS/jukebox-bluetooth.service" <<'EOF'
[Unit]
Description=JUKEBÜX Bluetooth-Wächter (Lautsprecher verbunden halten)
After=pipewire.service wireplumber.service

[Service]
ExecStart=%h/.local/bin/jukebox-bluetooth
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
EOF
cat > "$UNITS/jukebox-update.service" <<'EOF'
[Unit]
Description=JUKEBÜX automatische Wartung

[Service]
Type=oneshot
ExecStart=%h/.local/bin/jukebox-update --auto
TimeoutStartSec=1h
EOF
cat > "$UNITS/jukebox-update.timer" <<'EOF'
[Unit]
Description=JUKEBÜX automatische Wartung (wöchentlich)

[Timer]
OnCalendar=Sun *-*-* 04:00:00
RandomizedDelaySec=15min

[Install]
WantedBy=timers.target
EOF
ok "Bluetooth-Wächter und wöchentliche Wartung (Sonntag 4 Uhr)"

# ---------------------------------------------------------------------
# 7. Vollbild-Start (Kiosk)
# ---------------------------------------------------------------------
say "7/8 Vollbild-Start"
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/jukebox.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=JUKEBÜX
Comment=Jukebox im Vollbild starten
Exec=$BIN/jukebox-restart
Icon=multimedia-audio-player
Terminal=false
Categories=AudioVideo;
EOF

# Die Oberfläche startet als Benutzerdienst mit der grafischen Sitzung (Hyprland und niri)
cat > "$UNITS/jukebox-kiosk.service" <<'EOF'
[Unit]
Description=JUKEBÜX Oberfläche (Vollbild)
PartOf=graphical-session.target
After=graphical-session.target

[Service]
ExecStartPre=/bin/sleep 2
ExecStart=%h/.local/bin/jukebox-kiosk
Restart=no

[Install]
WantedBy=graphical-session.target
EOF

# Zur Sicherheit startet sie auch der Fenstermanager selbst (doppelt schadet nicht:
# ein laufender Dienst wird nicht ein zweites Mal gestartet)
KIOSK_CMD='systemctl --user import-environment WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE; systemctl --user start jukebox-kiosk.service'
HYPR="$HOME/.config/hypr/hyprland.conf"
NIRI="$HOME/.config/niri/config.kdl"
HYPR_LINE="exec-once = sh -c '$KIOSK_CMD'  # JUKEBÜX"
NIRI_LINE="spawn-at-startup \"sh\" \"-c\" \"$KIOSK_CMD\"  // JUKEBÜX"
remove_wm_lines() {
  for file in "$HYPR" "$NIRI"; do
    [ -f "$file" ] && [ -w "$file" ] && [ ! -L "$file" ] && sed -i '/JUKEBÜX$/d' "$file"
  done
  return 0
}
remove_wm_lines
rm -f "$HOME/.config/autostart/jukebox-kiosk.desktop"

if [ "$KIOSK" = 1 ]; then
  WM_DONE=""
  if [ -f "$HYPR" ] && [ -w "$HYPR" ] && [ ! -L "$HYPR" ]; then add_line "$HYPR" "$HYPR_LINE"; WM_DONE="Hyprland"; fi
  if [ -f "$NIRI" ] && [ -w "$NIRI" ] && [ ! -L "$NIRI" ]; then add_line "$NIRI" "$NIRI_LINE"; WM_DONE="${WM_DONE:+$WM_DONE und }niri"; fi
  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user enable jukebox-kiosk.service > /dev/null 2>&1 || true
  ok "Startet nach der Anmeldung automatisch im Vollbild${WM_DONE:+ (zusätzlich eingetragen bei $WM_DONE)}"
  # Bildschirm wach halten: jukebox-kiosk meldet der Sitzung «nicht sperren, nicht schlafen»
  # (systemd-inhibit), die Oberfläche hält den Bildschirm zusätzlich per Wake Lock an.
  ok "Bildschirm bleibt an, solange die JUKEBÜX läuft"
else
  systemctl --user disable jukebox-kiosk.service > /dev/null 2>&1 || true
  ok "Kein Vollbild-Start (im App-Menü als «JUKEBÜX» verfügbar)"
fi

# Automatische Anmeldung – je nach Anmeldemanager
session_file() {
  local name
  for name in "${DESKTOP_SESSION:-}" "${XDG_SESSION_DESKTOP:-}" hyprland-uwsm hyprland niri ryoku; do
    [ -n "$name" ] || continue
    name="${name##*/}"; name="${name%.desktop}"
    for dir in /usr/share/wayland-sessions /usr/local/share/wayland-sessions; do
      [ -f "$dir/$name.desktop" ] && { echo "$dir/$name.desktop"; return; }
    done
  done
  ls /usr/share/wayland-sessions/*.desktop 2>/dev/null | head -1
}
if [ "$AUTOLOGIN" = 1 ]; then
  ME="$(whoami)"
  DM="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service 2>/dev/null || true)"
  SESSION_FILE="$(session_file)"
  SESSION_NAME="$(basename "${SESSION_FILE:-}" .desktop)"
  SESSION_EXEC="$(sed -n 's/^Exec=//p' "${SESSION_FILE:-/dev/null}" 2>/dev/null | head -1)"
  case "$DM" in
    sddm)
      sudo mkdir -p /etc/sddm.conf.d
      printf '[Autologin]\nUser=%s\nSession=%s\nRelogin=false\n' "$ME" "$SESSION_NAME.desktop" \
        | sudo tee /etc/sddm.conf.d/90-jukebox-autologin.conf > /dev/null
      ok "Automatische Anmeldung für $ME (SDDM, Sitzung $SESSION_NAME)" ;;
    greetd)
      GREETD=/etc/greetd/config.toml
      if [ -f "$GREETD" ] && [ -n "$SESSION_EXEC" ]; then
        [ -f "$GREETD.bak-jukebox" ] || sudo cp "$GREETD" "$GREETD.bak-jukebox"
        # bestehenden [initial_session]-Block ersetzen
        sudo awk '/^\[/{skip=($0=="[initial_session]")} !skip' "$GREETD" | sudo tee "$GREETD.new" > /dev/null
        printf '\n[initial_session]\ncommand = "%s"\nuser = "%s"\n' "$SESSION_EXEC" "$ME" | sudo tee -a "$GREETD.new" > /dev/null
        sudo mv "$GREETD.new" "$GREETD"
        ok "Automatische Anmeldung für $ME (greetd, Sitzung $SESSION_NAME)"
      else
        warn "greetd gefunden, aber keine Sitzung erkannt – automatische Anmeldung bitte von Hand einrichten."
      fi ;;
    gdm)
      GDM=/etc/gdm/custom.conf
      sudo mkdir -p /etc/gdm; sudo touch "$GDM"
      [ -f "$GDM.bak-jukebox" ] || sudo cp "$GDM" "$GDM.bak-jukebox"
      grep -q '^\[daemon\]' "$GDM" || echo '[daemon]' | sudo tee -a "$GDM" > /dev/null
      sudo sed -i '/^[[:space:]]*#*[[:space:]]*AutomaticLoginEnable[[:space:]]*=/d; /^[[:space:]]*#*[[:space:]]*AutomaticLogin[[:space:]]*=/d' "$GDM"
      sudo sed -i "/^\[daemon\]/a AutomaticLoginEnable=true\nAutomaticLogin=$ME" "$GDM"
      ok "Automatische Anmeldung für $ME (GDM)" ;;
    lightdm)
      sudo groupadd -rf autologin; sudo gpasswd -a "$ME" autologin > /dev/null
      sudo mkdir -p /etc/lightdm/lightdm.conf.d
      printf '[Seat:*]\nautologin-user=%s\nautologin-session=%s\n' "$ME" "$SESSION_NAME" \
        | sudo tee /etc/lightdm/lightdm.conf.d/90-jukebox-autologin.conf > /dev/null
      ok "Automatische Anmeldung für $ME (LightDM)" ;;
    *)
      warn "Anmeldemanager «${DM:-keiner}» – automatische Anmeldung konnte nicht eingerichtet werden."
      warn "Bitte in den Ryoku-Einstellungen aktivieren oder mir die Ausgabe von jukebox-check schicken." ;;
  esac
fi

# ---------------------------------------------------------------------
# 8. Starten
# ---------------------------------------------------------------------
say "8/8 JUKEBÜX starten"
sudo systemctl daemon-reload
sudo systemctl enable jukebox.service > /dev/null 2>&1
sudo systemctl kill --signal=KILL jukebox 2>/dev/null || true
sudo systemctl restart jukebox.service
for i in $(seq 1 30); do curl -fs http://localhost:8000/api/health > /dev/null && break; sleep 1; done
curl -fs http://localhost:8000/api/health > /dev/null || die "Der Server startet nicht. Protokoll: journalctl -u jukebox -n 50"
ok "Server läuft"

if systemctl --user daemon-reload 2>/dev/null; then
  systemctl --user enable --now jukebox-bluetooth.service > /dev/null 2>&1 || true
  systemctl --user restart jukebox-bluetooth.service 2>/dev/null || true
  systemctl --user enable --now jukebox-update.timer > /dev/null 2>&1 || true
  ok "Bluetooth-Wächter und Wartung aktiv"
else
  warn "Benutzerdienste konnten nicht gestartet werden – sie starten nach dem nächsten Anmelden."
fi

IP="$(own_ip)"
SETUP_OPEN="$(curl -fs http://localhost:8000/api/info | grep -o '"setup_open":true' || true)"
STARTED=0
if [ "$KIOSK" = 1 ] && [ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
  systemctl --user import-environment WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE 2>/dev/null || true
  "$BIN/jukebox-restart" > /dev/null 2>&1 && STARTED=1
fi

echo
bold "Fertig! JUKEBÜX $NEW_VERSION ist installiert."
echo
if [ -n "$SETUP_OPEN" ]; then
  if [ "$STARTED" = 1 ]; then
    echo "   Der Einrichtungsassistent erscheint jetzt auf dem Bildschirm."
  else
    echo "   Beim nächsten Start (sudo reboot) erscheint der Einrichtungsassistent auf dem Bildschirm."
  fi
  echo "   Bequemer am PC:  http://${IP:-<IP>}:8000/setup   (Code steht auf dem Jukebox-Bildschirm)"
else
  echo "   Die bestehende Einrichtung wurde übernommen."
  echo "   Ändern: Wartungsmenü (Logo 2 Sekunden gedrückt halten) → Einrichtung erneut starten"
fi
echo "   Fernbedienung:   http://${IP:-<IP>}:8000/remote"
echo "   Musikordner:     ${MUSIC_DIR:-$HOME/Musik/Jukebox}"
echo "   Systemupdates:   von Hand mit «ryoku update» (die Sonntagswartung erneuert nur die JUKEBÜX)"
if [ "$KIOSK" = 1 ] && [ "$STARTED" = 0 ]; then echo "   Neu starten mit: sudo reboot"; fi
echo
