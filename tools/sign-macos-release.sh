#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${APP_PATH:-$ROOT/build/TelexMini.app}"
IDENTITY="${CODESIGN_IDENTITY:-Developer ID Application: Phuc Pham (HK495Y4H29)}"
TEAM_ID="HK495Y4H29"
INPUT="$APP/Contents/Library/Input Methods/TelexMini.app"
FRAMEWORKS="$APP/Contents/Frameworks"

if [[ ! -d "$APP" || ! -d "$INPUT" ]]; then
  echo "ERROR: Missing built TelexMini app or embedded InputMethodKit bundle." >&2
  exit 1
fi

if ! security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"$IDENTITY\""; then
  echo "ERROR: Required Developer ID signing identity is unavailable in the login keychain." >&2
  exit 1
fi

APP_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
INPUT_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INPUT/Contents/Info.plist")
if [[ "$APP_ID" != "com.telexmini.mac.settings" || "$INPUT_ID" != "com.telexmini.inputmethod.vietnamese" ]]; then
  echo "ERROR: Unexpected bundle identifiers: $APP_ID / $INPUT_ID" >&2
  exit 1
fi

# Sign nested framework bundles before their containing app.
for framework in "$FRAMEWORKS"/*.framework; do
  [[ -d "$framework" ]] || continue
  echo "Signing framework: $(basename "$framework")"
  INFO="$framework/Versions/A/Resources/Info.plist"
  [[ -f "$INFO" ]] || INFO="$framework/Resources/Info.plist"
  EXECUTABLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$INFO")
  VERSIONED_EXECUTABLE="$framework/Versions/A/$EXECUTABLE"
  [[ -f "$VERSIONED_EXECUTABLE" ]] || VERSIONED_EXECUTABLE="$framework/$EXECUTABLE"
  # Sign the Mach-O payload first, then its framework envelope. This avoids
  # stale App.cstemp resource entries with versioned Flutter framework symlinks.
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$VERSIONED_EXECUTABLE"
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$framework"
done

# Sign the embedded InputMethodKit app as its own code bundle.
echo "Signing embedded InputMethodKit bundle"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$INPUT"

# Sign the outer Flutter application last. Do not use --deep for signing.
echo "Signing TelexMini.app"
codesign --force --options runtime --timestamp \
  --entitlements "$ROOT/flutter_ui/macos/Runner/Release.entitlements" \
  --sign "$IDENTITY" "$APP"

# Strictly verify the complete nested signature graph.
codesign --verify --deep --strict --verbose=2 "$APP"
codesign --verify --strict --verbose=2 "$INPUT"

for bundle in "$APP" "$INPUT"; do
  DETAILS="$(codesign -dv --verbose=4 "$bundle" 2>&1)"
  printf '%s\n' "$DETAILS" | grep -Fq "TeamIdentifier=$TEAM_ID"
  printf '%s\n' "$DETAILS" | grep -Eq 'flags=.*runtime'
done

echo "SIGNING_STATUS=PASS"
echo "APP_BUNDLE_ID=$APP_ID"
echo "INPUT_BUNDLE_ID=$INPUT_ID"
echo "TEAM_ID=$TEAM_ID"
echo "IDENTITY=$IDENTITY"
echo "APP_PATH=$APP"
