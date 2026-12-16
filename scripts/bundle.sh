#!/bin/bash
# Builds build/OpenDive.app. A real signing identity keeps macOS permissions valid across rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=build/OpenDive.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/OpenDive" "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/Info.plist"

identity=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${identity:--}" "$app"
echo "Built $PWD/$app"
