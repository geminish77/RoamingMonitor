#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="Roaming Monitor.app"
codesign --verify --all-architectures --strict "$app"
archs=$(xcrun lipo -archs "$app/Contents/MacOS/RoamingMonitor")
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || exit 1
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]] || { echo "Invalid app version"; exit 1; }
base="RoamingMonitor-$version-universal"
stage=$(mktemp -d)
mkdir -p dist
ditto "$app" "$stage/$app"
cp README.md "$stage/"
sed "1s/.*/Wi-Fi Roaming Monitor $version/" INSTALL.txt > "$stage/INSTALL.txt"
ditto DEMO-045F60C0 "$stage/DEMO-045F60C0"
ditto Tools "$stage/Tools"
ditto -c -k --norsrc "$stage" "dist/$base.zip"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -fs HFS+ -volname "Roaming Monitor $version" -srcfolder "$stage" "dist/$base.dmg"
hdiutil verify "dist/$base.dmg"
cd dist
shasum -a 256 "$base.dmg" "$base.zip" > "$base-SHA256SUMS.txt"
