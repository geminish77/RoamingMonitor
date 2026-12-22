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
work=$(mktemp -d)
root="$work/payload"
stage="$work/image"
mkdir -p dist "$root" "$stage" "$work/resources"
ditto --norsrc "$app" "$root/$app"

# Always install this copy in /Applications, even if another copy exists on the Desktop.
pkgbuild --analyze --root "$root" "$work/components.plist"
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" \
  -c "Set :0:BundleIsVersionChecked true" -c "Set :0:BundleOverwriteAction upgrade" "$work/components.plist"
identifier="local.shawn.RoamingMonitor.installer"
pkgbuild --root "$root" --identifier "$identifier" --version "$version" \
  --install-location /Applications --component-plist "$work/components.plist" \
  --ownership recommended "$work/Monitor.pkg"
cat > "$work/Distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Wi-Fi Roaming Monitor $version</title>
  <welcome file="Welcome.html" mime-type="text/html"/>
  <conclusion file="Conclusion.html" mime-type="text/html"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="14.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="monitor"/></choices-outline>
  <choice id="monitor" visible="false" title="Roaming Monitor"><pkg-ref id="$identifier"/></choice>
  <pkg-ref id="$identifier" version="$version" onConclusion="none">#Monitor.pkg</pkg-ref>
</installer-gui-script>
XML
cat > "$work/resources/Welcome.html" <<HTML
<html><head><meta charset="UTF-8"></head><body style="font: 14px -apple-system">
<h2>Wi-Fi Roaming Monitor $version</h2><p>macOS 14 이상 · Apple Silicon 및 Intel</p>
<p>응용 프로그램 폴더에 Roaming Monitor를 설치합니다. 설치 전에 진행 중인 측정을 저장하고 기존 앱을 종료하세요.</p>
<p>기존 측정 기록과 설정은 유지됩니다. 설치에는 관리자 권한이 필요합니다.</p></body></html>
HTML
cat > "$work/resources/Conclusion.html" <<HTML
<html><head><meta charset="UTF-8"></head><body style="font: 14px -apple-system">
<h2>Roaming Monitor $version</h2><p>설치 프로그램을 닫고 응용 프로그램 폴더에서 Roaming Monitor를 실행하세요.</p>
<p>SSID와 BSSID를 확인하려면 위치 접근을 허용하세요. Start → DEMO에서 모의 테스트를 시작할 수 있습니다.</p></body></html>
HTML
args=(--distribution "$work/Distribution.xml" --resources "$work/resources" --package-path "$work")
if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then
  args+=(--sign "$INSTALLER_IDENTITY" --timestamp)
fi
productbuild "${args[@]}" "$work/$base.pkg"
pkgutil --expand-full "$work/$base.pkg" "$work/expanded"
installed="$work/expanded/Monitor.pkg/Payload/$app"
codesign --verify --all-architectures --strict "$installed"
diff -qr "$app" "$installed"
cp "$work/$base.pkg" "dist/$base.pkg"
cp "dist/$base.pkg" "$stage/"
sed "1s/.*/Wi-Fi Roaming Monitor $version/;s/RoamingMonitor-[0-9.]*-universal.pkg/$base.pkg/g" INSTALL.txt > "$stage/INSTALL.txt"
cp README.md "$stage/"
ditto DEMO-045F60C0 "$stage/DEMO-045F60C0"
ditto Tools "$stage/Tools"
hdiutil create -ov -format UDZO -fs HFS+ -volname "Roaming Monitor $version" -srcfolder "$stage" "dist/$base-installer.dmg"
hdiutil verify "dist/$base-installer.dmg"
cd dist
shasum -a 256 "$base.pkg" "$base-installer.dmg" > "$base-installer-SHA256SUMS.txt"
