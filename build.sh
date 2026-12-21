#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="Roaming Monitor.app"
tmp=$(mktemp -d)
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for arch in arm64 x86_64; do
  swiftc -module-cache-path "${SWIFT_MODULE_CACHE:-$tmp/cache}" -target "$arch-apple-macos14.0" -O -whole-module-optimization Sources/*.swift -o "$tmp/$arch"
done
xcrun lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$tmp/RoamingMonitor"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
mv "$tmp/RoamingMonitor" "$app/Contents/MacOS/RoamingMonitor"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --all-architectures --strict "$app"
xcrun lipo -archs "$app/Contents/MacOS/RoamingMonitor"
