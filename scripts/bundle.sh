#!/bin/bash
# Builds build/Cuvant.app (and optionally a universal binary / DMG for releases).
# A real signing identity keeps macOS permissions valid across rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."

universal=0
make_dmg=0
for arg in "$@"; do
    case "$arg" in
        --universal) universal=1 ;;
        --dmg) make_dmg=1 ;;
        *) echo "Usage: $0 [--universal] [--dmg]" >&2; exit 64 ;;
    esac
done

build_flags=(-c release)
if (( universal )); then
    build_flags+=(--arch arm64 --arch x86_64)
fi

swift build "${build_flags[@]}"
bin_dir="$(swift build "${build_flags[@]}" --show-bin-path)"

app=build/Cuvant.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# SwiftPM stamps the oldest supported macOS as the SDK, which gives the app old-style controls on a newer Mac.
vtool -set-build-version macos 15.0 "$(xcrun --show-sdk-version)" -replace -output "$app/Contents/MacOS/Cuvant" \
    "$bin_dir/Cuvant" 2> /dev/null
cp scripts/Info.plist "$app/Contents/Info.plist"
if [[ -n "${CUVANT_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $CUVANT_VERSION" "$app/Contents/Info.plist"
fi
cp brand/Cuvant.icns "$app/Contents/Resources/AppIcon.icns"
cp -R Config "$app/Contents/Resources/Config"

identity=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${identity:--}" "$app"
echo "Built $PWD/$app"

if (( make_dmg )); then
    version="${CUVANT_VERSION:-$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")}"
    dmg="build/Cuvant-$version.dmg"
    staging="$(mktemp -d)"
    trap 'rm -rf "$staging"' EXIT
    cp -R "$app" "$staging/"
    ln -s /Applications "$staging/Applications"
    rm -f "$dmg"
    hdiutil create -volname "Cuvant" -srcfolder "$staging" -ov -format UDZO "$dmg" > /dev/null
    echo "Built $PWD/$dmg"
fi
