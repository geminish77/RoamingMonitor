#!/bin/bash
# Preserve the executable bit when downloading the command through a browser.
set -euo pipefail
cd "$(dirname "$0")"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
[[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]]
grep -Fq "GitHub에서 $version 소스" install-local.sh || { echo 'Check pinned source version'; exit 1; }
bash -n install-local.sh
mkdir -p dist
stage=$(mktemp -d)
base="RoamingMonitor-$version-Local-Setup"
file="Install Roaming Monitor $version.command"
install -m 755 install-local.sh "$stage/$file"
(cd "$stage" && /usr/bin/zip -q -X "$base.zip" "$file")
ditto -x -k "$stage/$base.zip" "$stage/check"
test -x "$stage/check/$file"
cmp install-local.sh "$stage/check/$file"
mv "$stage/$base.zip" dist/
cd dist
shasum -a 256 "$base.zip" > "$base.zip.sha256"
