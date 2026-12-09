#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(pwd -P)
destination=/Applications/AppToggle.app
marker=Contents/Resources/AppToggle-source.txt
check_managed() {
    if [[ -e "$destination" ]]; then
        [[ -d "$destination" && ! -L "$destination" && -f "$destination/$marker" ]] || {
            printf 'Refusing to replace unrecognized %s. Preserve it and resolve the name collision manually.\n' "$destination" >&2; exit 2;
        }
        [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$destination/Contents/Info.plist") == local.apptoggle.mac && $(cat "$destination/$marker") == "$root" ]] || {
            printf 'Existing %s is not managed by this project; nothing was replaced.\n' "$destination" >&2; exit 2;
        }
    fi
}
check_managed
scripts/build-app.sh "${1:-release}"
IFS= read -r identity < signing-identity.txt
requirement="identifier \"local.apptoggle.mac\" and certificate leaf = H\"$identity\""
xcrun swiftc -parse-as-library -target arm64-apple-macosx13.0 scripts/InstallSupport.swift -o .build/install-support
staging=$(mktemp -d /Applications/.AppToggle-install.XXXXXX) || {
    printf 'Cannot write /Applications. Ask the owner to copy dist/AppToggle.app there; no sudo or permission changes were used.\n' >&2; exit 2;
}
trap 'rm -rf "$staging"' EXIT
ditto dist/AppToggle.app "$staging/New.app"
codesign --verify --strict -R="$requirement" "$staging/New.app"
.build/install-support quit "$root"
check_managed
if [[ -e "$destination" ]]; then mv "$destination" "$staging/Previous.app"; fi
if ! mv "$staging/New.app" "$destination"; then
    if [[ -e "$staging/Previous.app" ]]; then mv "$staging/Previous.app" "$destination"; fi
    printf 'Installation failed; the previous managed app was retained.\n' >&2
    exit 2
fi
if ! codesign --verify --strict -R="$requirement" "$destination"; then
    mv "$destination" "$staging/Rejected.app"
    if [[ -e "$staging/Previous.app" ]]; then mv "$staging/Previous.app" "$destination"; fi
    printf 'Installed signature verification failed; previous app restored.\n' >&2
    exit 2
fi
open -g "$destination" --args --background
printf 'Installed and requested background launch: %s\n' "$destination"
printf 'Stable local certificate identity: %s. Check actual AX trust after the owner’s initial authorization.\n' "$identity"
