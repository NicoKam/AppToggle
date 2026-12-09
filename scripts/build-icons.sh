#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")/.."
[[ $# -eq 0 ]] || { printf 'Usage: %s\n' "$0" >&2; exit 2; }
resources="$PWD/Resources"
staging=$(/usr/bin/mktemp -d /private/tmp/AppToggle-icon.XXXXXX)
trap '/bin/rm -rf "$staging"' EXIT
iconset="$staging/AppToggle.iconset"
/usr/bin/swift scripts/DrawAppIcon.swift "$resources" "$iconset"
/usr/bin/iconutil -c iconset -o "$staging/Validated.iconset" "$resources/AppToggle.icns"
printf 'App icon: %s/AppToggle.icns\nPreview: %s/AppToggle-preview-256.png\n' "$resources" "$resources"
