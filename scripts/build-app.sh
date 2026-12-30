#!/bin/bash
# Builds "build/Resize Windows.app".
#
# CODESIGN_IDENTITY  Signing identity to use. Defaults to "-", an ad-hoc signature.
set -euo pipefail
cd "$(dirname "$0")/.."

app="build/Resize Windows.app"

swift build -c release --product ResizeWindows
bin_dir="$(swift build -c release --show-bin-path)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin_dir/ResizeWindows" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$app"

echo "Built $app"
