#!/bin/sh
# Builds dist/Bloodlight.app. Takes an optional build number.
set -eu
cd "$(dirname "$0")/.."
app=dist/Bloodlight.app
plist=$app/Contents/Info.plist
version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp packaging/Info.plist "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion ${1:-1}" "$plist"
cp LICENSE packaging/Bloodlight.icns "$app/Contents/Resources/"
rm -rf "$app/Contents/Resources/fonts"
cp -R packaging/fonts "$app/Contents/Resources/"
blood build -o "$app/Contents/MacOS/Bloodlight"
codesign --force --sign - "$app"
