#!/bin/bash
# Produce a standalone, locally signed internal-test package; never install it.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")/.."
readonly root=$(pwd -P)
readonly identity=0E9152B441DA60DA0CD4CA7DC515436CCAFDCCDD
readonly requirement="identifier \"local.apptoggle.mac\" and certificate leaf = H\"$identity\""
[[ $# -eq 0 ]] || { printf 'Usage: %s\n' "$0" >&2; exit 2; }
readonly version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
readonly build_number=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && "$build_number" =~ ^[0-9]+$ ]] || {
    printf 'Invalid distribution version or build number.\n' >&2; exit 1;
}
readonly package_name="AppToggle-$version-build$build_number-internal-test"
# Never overwrite an earlier distribution or the developer's dist app.
[[ ! -e "dist/$package_name" && ! -L "dist/$package_name" && ! -e "dist/$package_name.zip" && ! -L "dist/$package_name.zip" ]] || {
    printf 'Distribution outputs already exist; preserve them before rebuilding.\n' >&2; exit 1;
}
/usr/bin/security find-identity -v -p codesigning | /usr/bin/grep -F "$identity" >/dev/null || {
    printf 'Existing WindowBookmarks Local Development identity %s unavailable; no fallback, certificate, or trust changes.\n' "$identity" >&2
    exit 1
}
scripts/build-icons.sh
/bin/bash -n scripts/install.command
/bin/mkdir -p dist
staging=$(/usr/bin/mktemp -d "$root/dist/.distribution.XXXXXX")
scratch_root=''
trap '/bin/rm -rf "$staging"; if [[ -n "$scratch_root" ]]; then /bin/rm -rf "$scratch_root"; fi' EXIT
# SwiftPM embeds its resource build fallback path as a string literal, outside
# debug-prefix-map. Keep that fallback nonpersonal; packaged resources win.
scratch_root=$(/usr/bin/mktemp -d /private/tmp/AppToggle-build.XXXXXX)
readonly package="$staging/$package_name"
readonly archive="$staging/$package_name.zip"
readonly bundle="$package/AppToggle.app"
/bin/mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
for arch in arm64 x86_64; do
    scratch="$scratch_root/$arch"
    args=(--scratch-path "$scratch" -c release --triple "$arch-apple-macosx13.0"
        -Xswiftc -debug-prefix-map -Xswiftc "$root=/AppToggle-source"
        -Xcc "-ffile-prefix-map=$root=/AppToggle-source")
    if ! /usr/bin/swift build "${args[@]}" --product AppToggle; then
        printf 'Required %s build failed; no single-architecture distribution substituted.\n' "$arch" >&2
        exit 1
    fi
    bin=$(/usr/bin/swift build "${args[@]}" --show-bin-path)
    /usr/bin/ditto "$bin/AppToggle" "$staging/AppToggle-$arch"
    /usr/bin/xcrun strip -S "$staging/AppToggle-$arch"
    if [[ "$arch" == arm64 ]]; then
        shopt -s nullglob
        for resources in "$bin"/*.bundle; do
            /usr/bin/ditto --rsrc --extattr --acl "$resources" "$bundle/Contents/Resources/$(basename "$resources")"
        done
    fi
done
/usr/bin/xcrun lipo -create "$staging/AppToggle-arm64" "$staging/AppToggle-x86_64" -output "$bundle/Contents/MacOS/AppToggle"
/bin/chmod 755 "$bundle/Contents/MacOS/AppToggle"
/usr/bin/ditto Info.plist "$bundle/Contents/Info.plist"
for notice in LICENSE THIRD-PARTY-LICENSES.txt; do
    /usr/bin/ditto "$notice" "$bundle/Contents/Resources/$notice"
done
/usr/bin/ditto Resources/AppToggle.icns "$bundle/Contents/Resources/AppToggle.icns"
printf 'AppToggle %s build %s internal-test; macOS 13+; arm64 + x86_64; local certificate; not notarized.\n' "$version" "$build_number" > "$bundle/Contents/Resources/AppToggle-distribution.txt"
/usr/bin/ditto scripts/install.command "$package/install.command"
/bin/chmod 755 "$package/install.command"
/usr/bin/plutil -lint "$bundle/Contents/Info.plist"
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$bundle/Contents/Info.plist") == AppToggle.icns ]]
/usr/bin/cmp Resources/AppToggle.icns "$bundle/Contents/Resources/AppToggle.icns"
for notice in LICENSE THIRD-PARTY-LICENSES.txt; do
    /usr/bin/cmp "$notice" "$bundle/Contents/Resources/$notice"
done
[[ $(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$bundle/Contents/Info.plist") == 13.0 ]]
/usr/bin/xcrun lipo "$bundle/Contents/MacOS/AppToggle" -verify_arch arm64 x86_64
for arch in arm64 x86_64; do
    metadata=$(/usr/bin/xcrun vtool -arch "$arch" -show-build "$bundle/Contents/MacOS/AppToggle")
    printf '%s\n' "$metadata"
    printf '%s\n' "$metadata" | /usr/bin/grep -Eq '^[[:space:]]*platform MACOS$'
    printf '%s\n' "$metadata" | /usr/bin/grep -Eq '^[[:space:]]*minos 13\.0$'
done
/usr/bin/codesign --force --sign "$identity" --timestamp=none --identifier local.apptoggle.mac -r="designated => $requirement" "$bundle"
/usr/bin/codesign --verify --deep --strict --all-architectures -R="$requirement" "$bundle"
/usr/bin/codesign -d -r- --verbose=4 "$bundle"
[[ ! -e "$bundle/Contents/Resources/AppToggle-source.txt" ]]
if /usr/bin/grep -a -F -l "$root" "$bundle/Contents/MacOS/AppToggle" "$bundle/Contents/_CodeSignature/CodeResources" "$package/install.command"; then
    printf 'Personal development path found in distribution; refusing to archive.\n' >&2
    exit 1
fi
/usr/bin/ditto -c -k --sequesterRsrc --keepParent --rsrc --extattr "$package" "$archive"
/usr/bin/unzip -t "$archive"
# Verify the actual archived app and executable installer, not just the build tree.
/usr/bin/ditto -x -k --rsrc --extattr "$archive" "$staging/extracted"
extracted="$staging/extracted/$package_name"
[[ -x "$extracted/install.command" ]]
/usr/bin/cmp scripts/install.command "$extracted/install.command"
/bin/bash -n "$extracted/install.command"
/usr/bin/plutil -lint "$extracted/AppToggle.app/Contents/Info.plist"
/usr/bin/cmp Resources/AppToggle.icns "$extracted/AppToggle.app/Contents/Resources/AppToggle.icns"
for notice in LICENSE THIRD-PARTY-LICENSES.txt; do
    /usr/bin/cmp "$notice" "$extracted/AppToggle.app/Contents/Resources/$notice"
done
/usr/bin/xcrun lipo "$extracted/AppToggle.app/Contents/MacOS/AppToggle" -verify_arch arm64 x86_64
/usr/bin/codesign --verify --deep --strict --all-architectures -R="$requirement" "$extracted/AppToggle.app"
/bin/mv "$package" "dist/$package_name"
/bin/mv "$archive" "dist/$package_name.zip"
/usr/bin/shasum -a 256 "dist/$package_name.zip"
printf 'Distribution directory: %s/dist/%s\n' "$root" "$package_name"
