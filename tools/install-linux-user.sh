#!/usr/bin/env bash
# TelexMini: user-only installation on an existing Linux desktop.
# No sudo, global key hooks, or automatic input-source selection.
set -euo pipefail

ACTION="${1:-install}"
MODE="${2:-full}"
case "$MODE" in full|engine-only) ;; *) echo "Expected full|engine-only" >&2; exit 2;; esac
case "$ACTION" in install|uninstall) ;; *)
  echo "Usage: $0 install|uninstall" >&2
  exit 2
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
BIN_HOME="$HOME/.local/bin"
LIBEXEC_HOME="$HOME/.local/libexec"
LIB_HOME="$HOME/.local/lib/fcitx5"
APP_HOME="$HOME/.local/opt/telexmini"
F5_DIR="$DATA_HOME/fcitx5"
IBUS_DIR="$DATA_HOME/ibus/component"
ENV_FILE="$HOME/.config/environment.d/telexmini-fcitx5.conf"
AUTOSTART="$CONFIG_HOME/autostart/telexmini-input-service.desktop"
PIDFILE="$HOME/.cache/telexmini-ibus-user.pid"

if [[ $EUID -eq 0 ]]; then
  echo "Run as an ordinary desktop user, never with sudo" >&2
  exit 3
fi

if [[ "$ACTION" == uninstall ]]; then
  # Never delete user dictionaries or the selected OS input source.
  for file in \
    "$LIBEXEC_HOME/telexmini-ibus" "$LIBEXEC_HOME/telexmini-ibus-bin" \
    "$IBUS_DIR/telexmini.xml" "$LIB_HOME/telexmini.so" "$LIB_HOME/libtelexmini.so" \
    "$F5_DIR/addon/telexmini.conf" "$F5_DIR/inputmethod/telexmini.conf" \
    "$BIN_HOME/telexmini" "$ENV_FILE" \
    "$DATA_HOME/applications/telexmini.desktop" "$AUTOSTART" \
    "$DATA_HOME/icons/hicolor/256x256/apps/telexmini.png"; do
    rm -f "$file"
  done
  if [[ -f "$PIDFILE" ]]; then
    pid="$(cat "$PIDFILE")"
    if [[ "$pid" =~ ^[0-9]+$ ]] &&
       ps -p "$pid" -o comm= 2>/dev/null | grep -q '^telexmini-ibus'; then
      kill "$pid" 2>/dev/null || true
    fi
    rm -f "$PIDFILE"
  fi
  rm -rf "$APP_HOME"
  echo "USER_ONLY_TELEXMINI_UNINSTALL=PASS"
  echo "CONFIG_AND_DICTIONARIES_PRESERVED=YES"
  exit 0
fi

APP="$ROOT/build/linux/TelexMini"
IBUS="$ROOT/build/linux-native/ibus"
FCITX="$ROOT/build/linux-native/fcitx5"
test -x "$APP/telexmini"
test -x "$IBUS/telexmini-ibus"
test -f "$IBUS/telexmini.xml"
test -f "$FCITX/telexmini.so"
test -f "$ROOT/Resources/english-core.txt"
ICON="$APP/share/icons/hicolor/256x256/apps/telexmini.png"
test -f "$ICON"

mkdir -p "$LIBEXEC_HOME" "$BIN_HOME" "$IBUS_DIR" "$LIB_HOME" \
  "$F5_DIR/addon" "$F5_DIR/inputmethod" \
  "$DATA_HOME/telexmini" "$DATA_HOME/applications" \
  "$DATA_HOME/icons/hicolor/256x256/apps" \
  "$CONFIG_HOME/autostart" "$HOME/.config/environment.d" \
  "$HOME/.cache" "$(dirname "$APP_HOME")"

# A .deb already owns /opt/telexmini and its system launcher. Install only the
# user input engines there; do not shadow apt updates with an older local GUI.
# AppImage uses full mode: create a stable user GUI + application launcher.
# Stage in the same filesystem and atomically swap the installed bundle.
# The old executable can remain mapped while its directory is renamed.
BACKUP=""
if [[ "$MODE" == full ]]; then
STAGE="$(mktemp -d "$(dirname "$APP_HOME")/.telexmini-stage.XXXXXXXX")"
BACKUP=""
cleanup() {
  if [[ -d "$STAGE" ]]; then rm -rf "$STAGE"; fi
}
trap cleanup EXIT
cp -a "$APP/." "$STAGE/"
if [[ -d "$APP_HOME" ]]; then
  BACKUP="$(mktemp -d "$(dirname "$APP_HOME")/.telexmini-prev.XXXXXXXX")"
  rmdir "$BACKUP"
  mv "$APP_HOME" "$BACKUP"
fi
if ! mv "$STAGE" "$APP_HOME"; then
  if [[ -n "$BACKUP" && -d "$BACKUP" ]]; then mv "$BACKUP" "$APP_HOME"; fi
  exit 1
fi

fi

# Never overwrite an executable or shared library which is currently mapped.
TMP_IBUS="$(mktemp "$LIBEXEC_HOME/.telexmini-ibus.XXXXXXXX")"
install -m 755 "$IBUS/telexmini-ibus" "$TMP_IBUS"
mv -f "$TMP_IBUS" "$LIBEXEC_HOME/telexmini-ibus-bin"
TMP_FCITX="$(mktemp "$LIB_HOME/.telexmini-fcitx.XXXXXXXX")"
install -m 644 "$FCITX/telexmini.so" "$TMP_FCITX"
mv -f "$TMP_FCITX" "$LIB_HOME/telexmini.so"
# Remove obsolete wrongly prefixed addon from older RC releases.
rm -f "$LIB_HOME/libtelexmini.so"
install -m 644 "$ROOT/linux_ime/fcitx5/telexmini-addon.conf" "$F5_DIR/addon/telexmini.conf"
install -m 644 "$ROOT/linux_ime/fcitx5/telexmini.conf" "$F5_DIR/inputmethod/telexmini.conf"
install -m 644 "$ROOT/Resources/english-core.txt" "$DATA_HOME/telexmini/english-core.txt"
install -m 644 "$ICON" "$DATA_HOME/icons/hicolor/256x256/apps/telexmini.png"

cat > "$LIBEXEC_HOME/telexmini-ibus" <<WRAPPER
#!/bin/sh
export TELEXMINI_LEXICON_PATH="$DATA_HOME/telexmini/english-core.txt"
exec "$LIBEXEC_HOME/telexmini-ibus-bin" "\$@"
WRAPPER
chmod 755 "$LIBEXEC_HOME/telexmini-ibus"
sed "s|<exec>.*</exec>|<exec>$LIBEXEC_HOME/telexmini-ibus --ibus</exec>|" \
  "$IBUS/telexmini.xml" > "$IBUS_DIR/telexmini.xml"

SYS_LIB="/usr/lib/$(gcc -dumpmachine)/fcitx5"
printf 'FCITX_ADDON_DIRS=%s:%s\n' "$LIB_HOME" "$SYS_LIB" > "$ENV_FILE"
if [[ "$MODE" == full ]]; then
  cat > "$BIN_HOME/telexmini" <<WRAPPER
#!/bin/sh
# The system Debian package takes precedence when installed later.
# Without the .deb, this launcher keeps using its AppImage copy.
if [ -x /usr/bin/telexmini ]; then
  exec /usr/bin/telexmini "\$@"
fi
exec "$APP_HOME/telexmini" "\$@"
WRAPPER
  chmod 755 "$BIN_HOME/telexmini"
fi

# Respect the user's explicit autostart preference; default OFF.
PREF="$CONFIG_HOME/telexmini/preferences.ini"
if [[ -f "$PREF" ]] &&
   grep -Eiq '^AutoStart[[:space:]]*=[[:space:]]*(true|1)[[:space:]]*$' "$PREF"; then
  cat > "$AUTOSTART" <<DESKTOP
[Desktop Entry]
Type=Application
Name=TelexMini input service
Exec=$LIBEXEC_HOME/telexmini-ibus
NoDisplay=true
X-GNOME-Autostart-enabled=true
OnlyShowIn=GNOME;
DESKTOP
else
  rm -f "$AUTOSTART"
fi

if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" && -n "${XDG_RUNTIME_DIR:-}" ]]; then
  if [[ ! -f "$PIDFILE" ]] || ! kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    nohup "$LIBEXEC_HOME/telexmini-ibus" > "$HOME/.cache/telexmini-ibus-user.log" 2>&1 </dev/null &
    echo $! > "$PIDFILE"
  fi
fi

# When a user previously installed AppImage, its ~/.local launcher shadows
# the .deb entry. Preserve the old app as rollback but direct the existing
# user launcher to the new system package after the user installs the engine.
if [[ "$MODE" == engine-only && -x /usr/bin/telexmini &&
      -f "$BIN_HOME/telexmini" && -x "$APP_HOME/telexmini" ]] &&
   grep -Fq "$APP_HOME/telexmini" "$BIN_HOME/telexmini"; then
  LAUNCH_BACKUP="$HOME/.cache/telexmini-launcher-before-deb.$(date +%Y%m%d%H%M%S)"
  cp -p "$BIN_HOME/telexmini" "$LAUNCH_BACKUP"
  cat > "$BIN_HOME/telexmini" <<WRAPPER
#!/bin/sh
if [ -x /usr/bin/telexmini ]; then
  exec /usr/bin/telexmini "\$@"
fi
exec "$APP_HOME/telexmini" "\$@"
WRAPPER
  chmod 755 "$BIN_HOME/telexmini"
  echo "USER_APPIMAGE_LAUNCHER_MIGRATED=YES"
  echo "USER_LAUNCHER_BACKUP=$LAUNCH_BACKUP"
fi

if [[ "$MODE" == full ]]; then
  cat > "$DATA_HOME/applications/telexmini.desktop" <<DESKTOP
[Desktop Entry]
Name=TelexMini
Exec=$BIN_HOME/telexmini
Type=Application
Terminal=false
Icon=telexmini
Categories=Utility;
DESKTOP
fi

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f "$DATA_HOME/icons/hicolor" >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DATA_HOME/applications" >/dev/null 2>&1 || true
fi

if [[ -n "$BACKUP" && -d "$BACKUP" ]]; then rm -rf "$BACKUP"; fi
echo "USER_ONLY_TELEXMINI_INSTALL=PASS"
echo "SUDO_OR_ADMIN=NOT_USED"
echo "INPUT_SOURCE_NOT_CHANGED=YES"
echo "Choose TelexMini in your desktop input-source settings."
