#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${APP_PATH:-$ROOT/build/TelexMini.app}"
PROFILE="${NOTARY_PROFILE:-TelexMiniNotary}"
RELEASE_DIR="${RELEASE_DIR:-$ROOT/dist}"
WORK="$ROOT/build/notarization"
SUBMIT_ZIP="$WORK/TelexMini-notary-submit.zip"
STAGE="$WORK/TelexMini-macOS"
FINAL_ZIP="$RELEASE_DIR/TelexMini-macOS-notarized.zip"
IDENTITY="Developer ID Application: Phuc Pham (HK495Y4H29)"

if [[ ! -d "$APP" ]]; then
  echo "ERROR: Missing $APP. Build and sign first." >&2
  exit 1
fi

codesign --verify --deep --strict --verbose=2 "$APP"
APP_DETAILS="$(codesign -dv --verbose=4 "$APP" 2>&1)"
printf '%s\n' "$APP_DETAILS" | grep -Fq "Authority=$IDENTITY"
printf '%s\n' "$APP_DETAILS" | grep -Fq "TeamIdentifier=HK495Y4H29"
printf '%s\n' "$APP_DETAILS" | grep -Eq 'flags=.*runtime'

# Fail before upload if notarization credentials are not already configured.
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null

rm -rf "$WORK"
mkdir -p "$WORK" "$RELEASE_DIR" "$STAGE"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$SUBMIT_ZIP"
test -s "$SUBMIT_ZIP"

echo "Submitting TelexMini to Apple Notary Service..."
SUBMISSION="$(xcrun notarytool submit "$SUBMIT_ZIP" --keychain-profile "$PROFILE" --wait --output-format json)"
printf '%s\n' "$SUBMISSION" > "$WORK/notary-submission.json"
STATUS="$(printf '%s\n' "$SUBMISSION" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("status", ""))')"
ID="$(printf '%s\n' "$SUBMISSION" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("id", ""))')"
echo "NOTARY_SUBMISSION_ID=$ID"
echo "NOTARY_STATUS=$STATUS"

if [[ "$STATUS" != "Accepted" ]]; then
  xcrun notarytool log "$ID" --keychain-profile "$PROFILE" "$WORK/notary-log.json" || true
  echo "ERROR: Apple did not accept the TelexMini submission. Review $WORK/notary-log.json" >&2
  exit 1
fi

echo "Stapling notarization ticket..."
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute -vv "$APP"

cat > "$STAGE/INSTALL.txt" <<'EOF'
TelexMini for macOS — Notarized Release
=======================================
1. Drag TelexMini.app into /Applications (or ~/Applications).
2. Open TelexMini.app once. It installs and registers its embedded
   InputMethodKit engine in ~/Library/Input Methods for the current user.
3. Sign out of macOS and sign back in after the first installation so the
   new input-source identifier is visible to the current login session.
4. Open System Settings > Keyboard > Text Input > Edit > +.
   Add TelexMini (V) under Vietnamese. Add its E mode if offered
   under English. Keep ABC as an independent fallback.
5. Select V or E in the macOS input menu. A first-time macOS sign-out/
   sign-in may be needed to refresh newly added input modes.
   Apple's "Installed Input Source" privacy notice is standard for
   third-party input methods, including Developer ID notarized apps.
6. Open TelexMini.app to edit dictionaries, snippets and other settings.
7. To uninstall, switch away from TelexMini, run the bundled
   "Uninstall TelexMini.command", then delete TelexMini.app.

Only one application is installed by the user. The native keyboard engine is
embedded in TelexMini.app and installed automatically on first launch.
EOF

ditto "$APP" "$STAGE/TelexMini.app"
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
rm -f "$FINAL_ZIP"
ditto -c -k --sequesterRsrc --keepParent "$STAGE" "$FINAL_ZIP"
test -s "$FINAL_ZIP"

codesign --verify --deep --strict "$STAGE/TelexMini.app"
xcrun stapler validate "$STAGE/TelexMini.app"
spctl --assess --type execute -vv "$STAGE/TelexMini.app"
shasum -a 256 "$FINAL_ZIP"
du -sh "$FINAL_ZIP"
echo "NOTARIZED_RELEASE_ZIP=$FINAL_ZIP"
