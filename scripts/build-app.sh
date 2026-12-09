#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-release}
case "$mode" in debug|release) ;; *) printf 'Usage: %s [debug|release]\n' "$0" >&2; exit 2 ;; esac
IFS= read -r identity < signing-identity.txt
[[ "$identity" =~ ^[0-9A-Fa-f]{40}$ ]] || { printf 'A fixed certificate SHA-1 is required; ad-hoc fallback is forbidden.\n' >&2; exit 2; }
security find-identity -v -p codesigning | grep -F "$identity" >/dev/null || {
    printf 'Configured local signing identity %s is unavailable. No certificate was created and no fallback used.\n' "$identity" >&2; exit 2;
}
requirement="identifier \"local.apptoggle.mac\" and certificate leaf = H\"$identity\""
scripts/build-icons.sh
swift build -c "$mode" --product AppToggle
bin=$(swift build -c "$mode" --show-bin-path)
mkdir -p dist Evidence
staging=$(mktemp -d "$PWD/dist/.staging.XXXXXX")
trap 'rm -rf "$staging"' EXIT
bundle="$staging/AppToggle.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Info.plist "$bundle/Contents/Info.plist"
cp "$bin/AppToggle" "$bundle/Contents/MacOS/AppToggle"
for notice in LICENSE THIRD-PARTY-LICENSES.txt; do
    cp "$notice" "$bundle/Contents/Resources/$notice"
done
cp Resources/AppToggle.icns "$bundle/Contents/Resources/AppToggle.icns"
printf '%s\n' "$(pwd -P)" > "$bundle/Contents/Resources/AppToggle-source.txt"
shopt -s nullglob
for resources in "$bin"/*.bundle; do
    ditto "$resources" "$bundle/Contents/Resources/$(basename "$resources")"
done
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign "$identity" --timestamp=none "$bundle"
codesign --verify --strict -R="$requirement" "$bundle"
codesign -d -r- --verbose=4 "$bundle" 2> Evidence/signing-final.txt
if [[ -e dist/AppToggle.app ]]; then mv dist/AppToggle.app "$staging/Previous.app"; fi
if ! mv "$bundle" dist/AppToggle.app; then
    if [[ -e "$staging/Previous.app" ]]; then mv "$staging/Previous.app" dist/AppToggle.app; fi
    printf 'Packaging failed; previous build restored.\n' >&2
    exit 2
fi
printf '%s\n' "$PWD/dist/AppToggle.app"
