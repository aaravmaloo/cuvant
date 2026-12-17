#!/bin/bash
# Builds build/Cuvant.app. A real signing identity keeps macOS permissions valid across rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=build/Cuvant.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# SwiftPM stamps the oldest supported macOS as the SDK, which gives the app old-style controls on a newer Mac.
vtool -set-build-version macos 15.0 "$(xcrun --show-sdk-version)" -replace -output "$app/Contents/MacOS/Cuvant" \
    "$(swift build -c release --show-bin-path)/Cuvant" 2> /dev/null
cp scripts/Info.plist "$app/Contents/Info.plist"
cp brand/Cuvant.icns "$app/Contents/Resources/AppIcon.icns"
cp -R Config "$app/Contents/Resources/Config"

identity=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${identity:--}" "$app"
echo "Built $PWD/$app"
