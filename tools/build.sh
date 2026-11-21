#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
FLUTTER_APP="$ROOT/flutter_ui/build/macos/Build/Products/Release/TelexMini.app"
APP="$BUILD/TelexMini.app"
INPUT="$APP/Contents/Library/Input Methods/TelexMini.app"
mkdir -p "$BUILD"

# Native input-method regression suite must pass before replacing any app bundle.
swiftc -swift-version 5 "$ROOT/Sources/ProductivityCore.swift" "$ROOT/Sources/SpellAdvisor.swift" "$ROOT/Sources/TelexComposer.swift" "$ROOT/Sources/DirectCommitPlan.swift" "$ROOT/Tests/EngineTests.swift" -o "$BUILD/telexmini-engine-tests"
(cd "$(dirname "$ROOT")" && "$BUILD/telexmini-engine-tests")

# One visible macOS application: Flutter Settings is the app users install and open.
bash "$ROOT/tools/build-flutter-ui.sh"
if [[ ! -d "$FLUTTER_APP" ]]; then
  echo "ERROR: Flutter TelexMini.app bundle missing: $FLUTTER_APP" >&2
  find "$ROOT/flutter_ui/build/macos/Build/Products/Release" -maxdepth 2 -name '*.app' -print >&2 || true
  exit 1
fi

rm -rf "$APP" "$BUILD/TelexMini Settings.app" "$BUILD/TelexMini-InputMethod.app" "$BUILD/TelexMini.iconset"
ditto "$FLUTTER_APP" "$APP"

# Give the single visible app the product name while preserving its bundle ID
# and the existing UserDefaults suite for settings migration.
/usr/libexec/PlistBuddy -c "Set :CFBundleName TelexMini" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string TelexMini" "$APP/Contents/Info.plist"

# Embed the native InputMethodKit bundle inside the one app. It is copied into
# ~/Library/Input Methods on first launch, so the user never installs a second app.
mkdir -p "$INPUT/Contents/MacOS" "$INPUT/Contents/Resources"
cp "$ROOT/Resources/Input-Info.plist" "$INPUT/Contents/Info.plist"
cp "$ROOT/Resources/english-core.txt" "$INPUT/Contents/Resources/english-core.txt"
cp "$APP/Contents/Resources/AppIcon.icns" "$INPUT/Contents/Resources/TelexMini.icns"
# Compact 18pt/2x macOS input-menu badges. TIFF is supported by Carbon TIS.
cp "$ROOT/Resources/TelexMini-Menu-V.tiff" "$INPUT/Contents/Resources/TelexMini-Menu-V.tiff"
cp "$ROOT/Resources/TelexMini-Menu-E.tiff" "$INPUT/Contents/Resources/TelexMini-Menu-E.tiff"
# Localized input-source names shown in macOS Keyboard > Add Input Source.
for locale in en vi; do
  mkdir -p "$INPUT/Contents/Resources/${locale}.lproj"
  cp "$ROOT/Resources/${locale}.lproj/InfoPlist.strings" \
    "$INPUT/Contents/Resources/${locale}.lproj/InfoPlist.strings"
done

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "${arch}-apple-macosx13.0" \
    -parse-as-library -framework AppKit -framework InputMethodKit \
    "$ROOT/Sources/ProductivityCore.swift" "$ROOT/Sources/DirectCommitPlan.swift" "$ROOT/Sources/TelexComposer.swift" "$ROOT/Sources/InputMain.swift" \
    -o "$BUILD/TelexMiniInput-${arch}"
done
lipo -create -output "$INPUT/Contents/MacOS/TelexMiniInput" \
  "$BUILD/TelexMiniInput-arm64" "$BUILD/TelexMiniInput-x86_64"
NATIVE_ARCHS=$(lipo -archs "$INPUT/Contents/MacOS/TelexMiniInput")
if [[ " $NATIVE_ARCHS " != *" arm64 "* || " $NATIVE_ARCHS " != *" x86_64 "* ]]; then
  echo "ERROR: Native IMK binary is missing arm64 or x86_64: $NATIVE_ARCHS" >&2
  exit 1
fi

# Do NOT ad-hoc sign the newly introduced InputMethodKit identifier.
# This build creates an unsigned nested input engine intentionally. The user
# signs the complete bundle later with tools/sign-macos-release.sh (Developer ID).
# A release must never be installed from this intermediate build step.
plutil -lint "$APP/Contents/Info.plist" "$INPUT/Contents/Info.plist"

APP_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
INPUT_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INPUT/Contents/Info.plist")
APP_NAME=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$APP/Contents/Info.plist")
if [[ "$APP_ID" != "com.telexmini.mac.settings" || "$INPUT_ID" != "com.telexmini.inputmethod.vietnamese" || "$APP_NAME" != "TelexMini" ]]; then
  echo "ERROR: Unexpected app metadata: $APP_NAME / $APP_ID / $INPUT_ID" >&2
  exit 1
fi
if find "$APP/Contents" -maxdepth 1 -name '*.app' | grep -q .; then
  echo "ERROR: Unexpected second top-level app bundle" >&2
  exit 1
fi

echo "BUILT SINGLE APP: $APP"
echo "APP_BUNDLE_ID=$APP_ID"
echo "EMBEDDED_INPUT_BUNDLE_ID=$INPUT_ID"
echo "NATIVE_ARCHS=$NATIVE_ARCHS"
du -sh "$APP" "$INPUT"
