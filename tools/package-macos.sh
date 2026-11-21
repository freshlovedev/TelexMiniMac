#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/TelexMini.app"
STAGE="$ROOT/build/TelexMini-macOS"
ARCHIVE="$ROOT/build/TelexMini-macOS.zip"

if [[ ! -d "$APP" ]]; then
  echo "ERROR: Missing single TelexMini.app. Run tools/build.sh first." >&2
  exit 1
fi
INPUT="$APP/Contents/Library/Input Methods/TelexMini.app"
for bundle in "$APP" "$INPUT"; do
  if [[ ! -d "$bundle" ]]; then
    echo "ERROR: Missing bundle inside TelexMini.app: $bundle" >&2
    exit 1
  fi
  codesign --verify --deep --strict "$bundle"
done
APP_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
INPUT_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INPUT/Contents/Info.plist")
[[ "$APP_ID" == "com.telexmini.mac.settings" ]]
[[ "$INPUT_ID" == "com.telexmini.inputmethod.vietnamese" ]]

rm -rf "$STAGE" "$ARCHIVE"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/TelexMini.app"
cat > "$STAGE/INSTALL.txt" <<'EOF'
TelexMini for macOS — ONE APP INSTALL
=====================================
1. Drag TelexMini.app into /Applications (or ~/Applications).
2. Open TelexMini.app once. It automatically installs and registers its
   embedded InputMethodKit engine in ~/Library/Input Methods.
3. After the first install (or the first install of a new input-source ID),
   sign out of your macOS account and sign back in. macOS 27 can return success
   from registration while withholding a new input-source ID until next login.
4. Open System Settings > Keyboard > Text Input > Edit, then add
   TelexMini Vietnamese under Vietnamese if it is not already enabled.
5. Open TelexMini.app whenever you want to edit dictionaries, snippets,
   language priority, Telex/VNI or other settings.

Only TelexMini.app is installed by the user. The native keyboard engine is
embedded inside the app and is installed automatically on first launch.
Settings and dictionaries remain local to this Mac.

To remove the input source, first sign out or switch to another input source,
then run the bundled "Uninstall TelexMini.command". Afterwards delete
TelexMini.app from Applications.

This is a local development build with ad-hoc signing, NOT a notarized public
distribution package. Public release requires Developer ID signing and
Apple notarization.
EOF
cat > "$STAGE/Uninstall TelexMini.command" <<'EOF'
#!/bin/bash
set -euo pipefail
INPUT="$HOME/Library/Input Methods/TelexMini.app"
if [[ -d "$INPUT" ]]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$INPUT" 2>/dev/null || true
  rm -rf "$INPUT"
fi
rm -rf "$HOME/Library/Application Support/TelexMini/InputMethodInstall/TelexMini.staging.app"
echo "TelexMini input engine removed. You can now delete TelexMini.app from Applications."
read -r -p "Press Return to close..."
EOF
chmod +x "$STAGE/Uninstall TelexMini.command"
ditto -c -k --sequesterRsrc --keepParent "$STAGE" "$ARCHIVE"
test -s "$ARCHIVE"
unzip -l "$ARCHIVE" | grep -E 'TelexMini.app/Contents/Library/Input Methods/TelexMini.app/Contents/MacOS/TelexMiniInput|TelexMini.app/Contents/MacOS/TelexMini$|Uninstall TelexMini.command|INSTALL.txt'
echo "MACOS_ARCHIVE=$ARCHIVE"
du -sh "$STAGE" "$ARCHIVE"
shasum -a 256 "$ARCHIVE"
