#!/bin/bash
set -euo pipefail

INPUT="$HOME/Library/Input Methods/TelexMini.app"
EMBEDDED="/Applications/TelexMini.app/Contents/Library/Input Methods/TelexMini.app"

echo "== Installed bundles =="
ls -ld "$INPUT" "$EMBEDDED" 2>&1 || true
echo "== Potential duplicate bundles =="
find "$HOME/Library/Input Methods" -maxdepth 1 -name '*.app*' -print 2>/dev/null || true

if [[ -d "$INPUT" ]]; then
  echo "== Installed bundle identity =="
  /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INPUT/Contents/Info.plist" || true
  /usr/libexec/PlistBuddy -c 'Print :LSBackgroundOnly' "$INPUT/Contents/Info.plist" || true
  echo "== Installed signature (verification only) =="
  codesign --verify --strict "$INPUT" 2>&1 && echo "Signature: PASS" || echo "Signature: FAIL"
fi

echo "== Input Sources registered in macOS =="
/usr/bin/swift "$(cd "$(dirname "$0")" && pwd)/diagnose-macos-input-source.swift"

echo "== Remediation guidance =="
echo "If the bundle exists but no TelexMini input source is listed, registration has not become visible."
echo "Do not edit Info.plist inside a signed release or repeatedly notarize."
echo "Check the Input Sources add dialog after a fresh user login."
