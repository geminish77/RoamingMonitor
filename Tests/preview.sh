#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
mkdir -p dist
sed -n '1,7p;/^struct AssociationBanner:/,/^}/p' Sources/Dashboard.swift > "$tmp/Banner.swift"
swiftc -module-cache-path "$tmp/cache" Sources/{Storage,Analysis}.swift "$tmp/Banner.swift" Tests/BannerPreview.swift -o "$tmp/preview"
"$tmp/preview" "$PWD/dist/BannerPreview.png"
