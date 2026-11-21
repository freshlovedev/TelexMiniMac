#!/usr/bin/env bash
# Validate Linux releases without installing into the actual home/system.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${TELEXMINI_DIST_DIR:-$ROOT/build/linux-distributions}"
DEB="$OUT/telexmini_2.4.1~rc5_amd64.deb"
APPIMAGE="$OUT/TelexMini-2.4.1-rc5-x86_64.AppImage"
test -s "$DEB"
test -x "$APPIMAGE"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
dpkg-deb -f "$DEB" Package Architecture Version
test "$(dpkg-deb -f "$DEB" Package)" = telexmini
test "$(dpkg-deb -f "$DEB" Architecture)" = amd64
dpkg-deb -x "$DEB" "$WORK/deb"
test -x "$WORK/deb/usr/bin/telexmini"
test -x "$WORK/deb/opt/telexmini/build/linux/TelexMini/telexmini"
test -s "$WORK/deb/usr/share/icons/hicolor/256x256/apps/telexmini.png"
grep -qx 'Exec=/usr/bin/telexmini' "$WORK/deb/usr/share/applications/telexmini.desktop"
cmp "$ROOT/flutter_ui/linux/icons/telexmini.png" \
  "$WORK/deb/usr/share/icons/hicolor/256x256/apps/telexmini.png"
(
  cd "$WORK"
  "$APPIMAGE" --appimage-extract >/dev/null
  test -x squashfs-root/AppRun
  test -x squashfs-root/usr/share/telexmini/build/linux/TelexMini/telexmini
  test -f squashfs-root/usr/share/telexmini/tools/install-linux-user.sh
  cmp "$ROOT/flutter_ui/linux/icons/telexmini.png" squashfs-root/telexmini.png
)
# Avoid any real desktop registration/auto-start during QA.
export HOME="$WORK/user-appimage"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CONFIG_HOME="$HOME/.config"
unset DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR
mkdir -p "$HOME"
bash "$WORK/squashfs-root/usr/share/telexmini/tools/install-linux-user.sh" install full
test -x "$HOME/.local/opt/telexmini/telexmini"
test -f "$HOME/.local/share/ibus/component/telexmini.xml"
test -f "$HOME/.local/share/fcitx5/inputmethod/telexmini.conf"
test -f "$HOME/.local/share/icons/hicolor/256x256/apps/telexmini.png"
test -f "$HOME/.local/share/applications/telexmini.desktop"
# A later Debian install must transparently take priority over portable GUI.
grep -Fq 'exec /usr/bin/telexmini' "$HOME/.local/bin/telexmini"
bash "$WORK/squashfs-root/usr/share/telexmini/tools/install-linux-user.sh" uninstall
test ! -e "$HOME/.local/opt/telexmini"
test ! -e "$HOME/.local/share/applications/telexmini.desktop"
export HOME="$WORK/user-deb"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CONFIG_HOME="$HOME/.config"
mkdir -p "$HOME"
bash "$WORK/deb/opt/telexmini/tools/install-linux-user.sh" install engine-only
test -f "$HOME/.local/share/ibus/component/telexmini.xml"
test -f "$HOME/.local/share/fcitx5/inputmethod/telexmini.conf"
test ! -e "$HOME/.local/opt/telexmini"
test ! -e "$HOME/.local/share/applications/telexmini.desktop"
# Test the older AppImage launcher migration without touching the real home.
export HOME="$WORK/user-upgrade"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CONFIG_HOME="$HOME/.config"
mkdir -p "$HOME/.local/opt/telexmini" "$HOME/.local/bin"
touch "$HOME/.local/opt/telexmini/telexmini"
chmod 755 "$HOME/.local/opt/telexmini/telexmini"
printf '#!/bin/sh\nexec "%s/.local/opt/telexmini/telexmini" "$@"\n' "$HOME" > "$HOME/.local/bin/telexmini"
chmod 755 "$HOME/.local/bin/telexmini"
bash "$WORK/deb/opt/telexmini/tools/install-linux-user.sh" install engine-only > "$WORK/migration.log"
if [[ -x /usr/bin/telexmini ]]; then
  grep -q 'USER_APPIMAGE_LAUNCHER_MIGRATED=YES' "$WORK/migration.log"
  grep -Fq 'exec /usr/bin/telexmini' "$HOME/.local/bin/telexmini"
fi
echo "LINUX_DESKTOP_DISTRIBUTIONS_QA=PASS"
sha256sum "$APPIMAGE" "$DEB"
