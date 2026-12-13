#!/usr/bin/env bash
# Optional: Pegli schaltet den Ruhezustand ohne Passwortdialog um.
# Legt /etc/sudoers.d/pegli-pmset an, das genau zwei Befehle ohne Passwort erlaubt:
#   /usr/bin/pmset -a disablesleep 0   und   /usr/bin/pmset -a disablesleep 1
# Sonst nichts. Ohne diese Regel fragt Pegli bei jedem Umschalten nach dem Admin-Passwort.
#
#   sudo scripts/sleep-sudoers.sh            # einrichten
#   sudo scripts/sleep-sudoers.sh remove     # wieder entfernen
# Ohne Klon: curl -fsSL https://raw.githubusercontent.com/hannokuegler/pegli/main/scripts/sleep-sudoers.sh | sudo bash
#            (… | sudo bash -s -- remove)
set -euo pipefail

# Dateiname ohne Punkt: sudo ignoriert Dateien in sudoers.d, deren Name einen Punkt enthält.
FILE="/etc/sudoers.d/pegli-pmset"

[ "$(id -u)" = 0 ] || { echo "Bitte mit sudo ausführen: sudo $0 ${1:-}" >&2; exit 1; }

case "${1:-install}" in
  remove)
    rm -f "$FILE"
    echo "Entfernt: $FILE – Pegli fragt wieder nach dem Passwort."
    ;;
  install)
    # Der Mensch hinter sudo, nicht root.
    TARGET_USER="${SUDO_USER:-}"
    if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = root ]; then
      echo "Kein Benutzer erkannt – bitte als normaler Benutzer mit sudo starten." >&2
      exit 1
    fi
    [[ "$TARGET_USER" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "Ungewöhnlicher Benutzername: $TARGET_USER" >&2; exit 1; }

    # macOS liest sudoers.d nur mit dieser Zeile in /etc/sudoers (Standard seit Jahren).
    if ! grep -Eq '^[#@]includedir[[:space:]]+(/private)?/etc/sudoers\.d' /etc/sudoers; then
      echo "/etc/sudoers bindet sudoers.d nicht ein – Regel würde nicht greifen. Abbruch." >&2
      exit 1
    fi

    TMP="$(mktemp)"
    trap 'rm -f "$TMP"' EXIT
    # Muss Wort für Wort zu SleepSetting.sudoArguments passen (geprüft per Pegli --selftest).
    cat > "$TMP" <<EOF
# Pegli: Ruhezustand ohne Passwort umschalten (scripts/sleep-sudoers.sh)
$TARGET_USER ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
EOF
    visudo -cf "$TMP" >/dev/null || { echo "visudo lehnt die Regel ab – nichts geändert." >&2; exit 1; }
    install -m 0440 -o root -g wheel "$TMP" "$FILE"
    echo "Eingerichtet: $FILE (für $TARGET_USER)."
    echo "Test: in Pegli umschalten – es darf kein Passwortdialog mehr kommen."
    ;;
  *)
    echo "Aufruf: sudo $0 [install|remove]" >&2
    exit 1
    ;;
esac
