#!/bin/sh
# Builds dist/Bloodlight.app.
set -eu
cd "$(dirname "$0")/.."
app=dist/Bloodlight.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp packaging/Info.plist "$app/Contents/Info.plist"
cp -R packaging/fonts "$app/Contents/Resources/"
blood build -o "$app/Contents/MacOS/Bloodlight"
codesign --force --sign - "$app"
