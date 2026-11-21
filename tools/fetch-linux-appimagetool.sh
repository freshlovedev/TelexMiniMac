#!/usr/bin/env bash
# Download only the official versioned release; verify GitHub SHA256 digest.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/build/tools/appimagetool-x86_64.AppImage"
TAG="1.9.1"
API="https://api.github.com/repos/AppImage/appimagetool/releases/tags/$TAG"
mkdir -p "$(dirname "$DEST")"
JSON="$(mktemp)"
TEMP="$(mktemp)"
trap 'rm -f "$JSON" "$TEMP"' EXIT
curl -fsSL --retry 2 "$API" -o "$JSON"
readarray -t fields < <(python3 - "$JSON" <<'PY'
import json,sys
with open(sys.argv[1],encoding="utf-8") as f: data=json.load(f)
matches=[x for x in data.get("assets",[]) if x.get("name")=="appimagetool-x86_64.AppImage"]
if len(matches)!=1 or not matches[0].get("digest","").startswith("sha256:"):
    raise SystemExit("AppImage tool release digest unavailable")
print(matches[0]["browser_download_url"])
print(matches[0]["digest"].removeprefix("sha256:"))
PY
)
curl -fL --retry 2 "${fields[0]}" -o "$TEMP"
printf '%s  %s\n' "${fields[1]}" "$TEMP" | sha256sum -c -
install -m 755 "$TEMP" "$DEST"
echo "APPIMAGETOOL=$DEST"
