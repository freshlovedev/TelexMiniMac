#!/usr/bin/env bash
# TelexMini Linux desktop distributions: AppImage (portable) and Debian package.
# This script NEVER installs anything into the host and NEVER invokes sudo.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
OUT="${TELEXMINI_DIST_DIR:-$BUILD/linux-distributions}"
ARCHIVE="${TELEXMINI_LINUX_ARCHIVE:-$BUILD/TelexMini-Linux-x86_64.tar.gz}"
PACKAGE_VERSION="${TELEXMINI_DEB_VERSION:-2.4.1~rc5}"
APPIMAGE_NAME="TelexMini-2.4.1-rc5-x86_64.AppImage"
DEB_NAME="telexmini_${PACKAGE_VERSION}_amd64.deb"

[[ "$(uname -s)" == Linux && "$(uname -m)" == x86_64 ]] || {
  echo "Build on Linux x86_64 (Ubuntu recommended)." >&2; exit 2;
}
command -v dpkg-deb >/dev/null || { echo "dpkg-deb missing" >&2; exit 2; }
command -v tar >/dev/null || { echo "tar missing" >&2; exit 2; }
bash -n "$ROOT/tools/install-linux-user.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Prefer a current, fully tested Linux build; otherwise import the existing
# Linux package and OVERLAY only the latest installer and icon. This fallback
# is for packaging QA and must not be called a freshly rebuilt Linux engine.
SOURCE="${TELEXMINI_LINUX_BUNDLE_DIR:-$BUILD/TelexMini-Linux-x86_64}"
if [[ ! -x "$SOURCE/build/linux/TelexMini/telexmini" ]]; then
  [[ -f "$ARCHIVE" ]] || { echo "No built Linux bundle or archive at $ARCHIVE" >&2; exit 3; }
  mkdir -p "$WORK/extracted"
  tar -xzf "$ARCHIVE" -C "$WORK/extracted"
  SOURCE="$WORK/extracted/TelexMini-Linux-x86_64"
  echo "WARNING: packaging older Linux binary; rebuild the Linux UI/engine before release." >&2
fi

for required in \
  build/linux/TelexMini/telexmini \
  build/linux/TelexMini/data/flutter_assets \
  build/linux-native/ibus/telexmini-ibus \
  build/linux-native/ibus/telexmini.xml \
  build/linux-native/fcitx5/telexmini.so \
  linux_ime/fcitx5/telexmini.conf \
  linux_ime/fcitx5/telexmini-addon.conf \
  Resources/english-core.txt; do
  [[ -e "$SOURCE/$required" ]] || { echo "Missing $required" >&2; exit 4; }
done
mkdir -p "$WORK/payload"
cp -a "$SOURCE/." "$WORK/payload/"
install -m 755 "$ROOT/tools/install-linux-user.sh" "$WORK/payload/tools/install-linux-user.sh"
install -Dm644 "$ROOT/flutter_ui/linux/icons/telexmini.png" \
  "$WORK/payload/build/linux/TelexMini/share/icons/hicolor/256x256/apps/telexmini.png"
# The Flutter asset is file-backed; put brand #2 into preview bundles as well.
install -Dm644 "$ROOT/flutter_ui/assets/telexmini-icon.png" \
  "$WORK/payload/build/linux/TelexMini/data/flutter_assets/assets/telexmini-icon.png"
install -Dm644 "$ROOT/linux_ime/fcitx5/telexmini.conf" \
  "$WORK/payload/linux_ime/fcitx5/telexmini.conf"
install -Dm644 "$ROOT/linux_ime/fcitx5/telexmini-addon.conf" \
  "$WORK/payload/linux_ime/fcitx5/telexmini-addon.conf"
test -x "$WORK/payload/build/linux/TelexMini/telexmini"
mkdir -p "$OUT"
# Debian package: ordinary graphical launcher + native payload for the wizard.
PKG="$WORK/deb"
mkdir -p "$PKG/opt/telexmini" "$PKG/usr/bin" "$PKG/usr/share/applications" \
  "$PKG/usr/share/icons/hicolor/256x256/apps" "$PKG/DEBIAN"
cp -a "$WORK/payload/." "$PKG/opt/telexmini/"
cat > "$PKG/usr/bin/telexmini" <<'LAUNCH'
#!/bin/sh
exec /opt/telexmini/build/linux/TelexMini/telexmini "$@"
LAUNCH
chmod 755 "$PKG/usr/bin/telexmini"
cat > "$PKG/usr/share/applications/telexmini.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=TelexMini
Comment=Offline bilingual Vietnamese and English input
Exec=/usr/bin/telexmini
Icon=telexmini
Terminal=false
Categories=Utility;TextEditor;
StartupNotify=true
DESKTOP
install -m 644 "$ROOT/flutter_ui/linux/icons/telexmini.png" \
  "$PKG/usr/share/icons/hicolor/256x256/apps/telexmini.png"
cat > "$PKG/DEBIAN/control" <<CONTROL
Package: telexmini
Version: $PACKAGE_VERSION
Section: utils
Priority: optional
Architecture: amd64
Maintainer: TelexMini Project
Depends: libc6, libstdc++6, libgtk-3-0 | libgtk-3-0t64
Description: TelexMini Vietnamese and English typing utility
 Offline typing settings with user-installed IBus and Fcitx5 input engines.
 Input-source setup is opt-in and never changes the current keyboard silently.
CONTROL
# No root install-time hook installs input methods for other users.
# If the package was built on a newer Ubuntu, its libc dependencies may be
# newer than the control file indicates: always test on the actual target OS.
dpkg-deb --root-owner-group --build "$PKG" "$OUT/$DEB_NAME"
dpkg-deb --info "$OUT/$DEB_NAME" >/dev/null
dpkg-deb --contents "$OUT/$DEB_NAME" > "$WORK/package-contents.txt"
grep -q '/opt/telexmini/build/linux/TelexMini/telexmini' "$WORK/package-contents.txt"

# AppImage layout: payload is self-contained under usr/share, AppRun is a
# graphical entry point (there is no installer or sudo in this launcher).
APPDIR="$WORK/TelexMini.AppDir"
mkdir -p "$APPDIR/usr/share/telexmini" "$APPDIR/usr/share/icons/hicolor/256x256/apps"
cp -a "$WORK/payload/." "$APPDIR/usr/share/telexmini/"
install -m 644 "$ROOT/flutter_ui/linux/icons/telexmini.png" "$APPDIR/telexmini.png"
install -m 644 "$ROOT/flutter_ui/linux/icons/telexmini.png" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps/telexmini.png"
ln -s telexmini.png "$APPDIR/.DirIcon"
cat > "$APPDIR/telexmini.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=TelexMini
Comment=Offline bilingual Vietnamese and English input
Exec=telexmini
Icon=telexmini
Terminal=false
Categories=Utility;TextEditor;
StartupNotify=true
X-AppImage-Name=TelexMini
X-AppImage-Version=2.4.1-rc5
X-AppImage-Arch=x86_64
DESKTOP
cat > "$APPDIR/AppRun" <<'RUN'
#!/bin/sh
HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
exec "$HERE/usr/share/telexmini/build/linux/TelexMini/telexmini" "$@"
RUN
chmod 755 "$APPDIR/AppRun"
# Don't try to "run" AppImage from a macOS machine or substitute a tarball.
# Appimagetool is deliberately explicit, so release pipelines can pin hashes.
APPIMAGETOOL="${APPIMAGETOOL:-}"
if [[ -z "$APPIMAGETOOL" ]]; then
  APPIMAGETOOL="$(command -v appimagetool || true)"
fi
if [[ -n "$APPIMAGETOOL" ]]; then
  # appimagetool itself can be an AppImage and need --appimage-extract-and-run.
  if [[ "$APPIMAGETOOL" == *.AppImage ]]; then
    ARCH=x86_64 "$APPIMAGETOOL" --appimage-extract-and-run "$APPDIR" "$OUT/$APPIMAGE_NAME"
  else
    ARCH=x86_64 "$APPIMAGETOOL" "$APPDIR" "$OUT/$APPIMAGE_NAME"
  fi
  chmod 755 "$OUT/$APPIMAGE_NAME"
  echo "APPIMAGE=$OUT/$APPIMAGE_NAME"
  sha256sum "$OUT/$APPIMAGE_NAME"
else
  echo "WARNING: appimagetool not found; .deb created, AppImage not produced." >&2
  echo "Set APPIMAGETOOL=/path/to/appimagetool-x86_64.AppImage to build both." >&2
fi
echo "DEB=$OUT/$DEB_NAME"
sha256sum "$OUT/$DEB_NAME"
