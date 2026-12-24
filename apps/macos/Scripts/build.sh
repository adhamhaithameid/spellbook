#!/bin/bash
# Builds Spellbook.app in apps/macos/build.
#   build.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."
profile=${1:-debug}
Scripts/engine.sh "$profile"
swift build -c "$profile" --product Spellbook
app=build/Spellbook.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -f "$(swift build -c "$profile" --show-bin-path)/Spellbook" "$app/Contents/MacOS/"
cp -f Resources/Info.plist "$app/Contents/"
cp -f Resources/icon.icns "$app/Contents/Resources/"
# A local signature. A release needs the owner's Apple certificate.
codesign --force --sign - "$app"
echo "$PWD/$app"
