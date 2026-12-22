#!/bin/bash
# Local source installer for macOS. Run as the user who will use the app.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
repo=https://github.com/geminish77/RoamingMonitor.git
revision=ec3e196f299d566b8c97406c1a0cffc4515c0216
name="Roaming Monitor Local.app"
bundle=local.shawn.RoamingMonitor
dest="$HOME/Applications"
folder="$HOME/Library/Application Support/RoamingMonitor/Backups"
fail() { printf '설치 중단 — %s\n' "$*" >&2; exit 1; }
[[ $(uname -s) == Darwin ]] || fail "macOS 전용입니다."
[[ $EUID -ne 0 ]] || fail "sudo 없이 일반 계정으로 실행하세요."
[[ ${HOME:-} == /* && "$HOME" != / ]] || fail "사용자 홈 폴더를 확인하세요."
os=$(sw_vers -productVersion)
(( ${os%%.*} >= 14 )) || fail "macOS 14 이상이 필요합니다."
launch=yes
case "${1:-}" in
  --no-launch) launch=no ;;
  --test-install)
    launch=no
    dest=$(mktemp -d)
    folder="$dest/Backups"
    echo "테스트 설치 위치: $dest"
    ;;
  "") ;;
  *) fail "사용법: bash install-local.sh [--no-launch]" ;;
esac
target="$dest/$name"
check_target() {
  [[ ! -L "$target" ]] || fail "설치 위치가 심볼릭 링크입니다."
  if [[ -e "$target" ]]; then
    local existing
    existing=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist" 2>/dev/null || true)
    [[ "$existing" == "$bundle" ]] || fail "같은 이름의 다른 파일이 있습니다. $target"
    if pgrep -x RoamingMonitor >/dev/null; then
      fail "측정을 저장하고 Roaming Monitor를 ⌘Q로 종료한 뒤 다시 실행하세요."
    fi
  fi
}
tools_ready() {
  xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1 &&
    xcrun --sdk macosx --show-sdk-path >/dev/null 2>&1 && xcrun --find git >/dev/null 2>&1
}
check_target
echo '[1/4] Apple 개발 도구 확인'
if ! tools_ready; then
  echo "Apple 설치 창에서 Command Line Tools 설치를 승인하세요. 설치 후 자동으로 계속합니다."
  xcode-select --install || fail "개발 도구 설치를 마친 뒤 다시 실행하세요."
  for ((i=0;i<360;i++)); do
    if tools_ready; then break; fi
    sleep 5
  done
  tools_ready || fail "개발 도구 설치를 마친 뒤 다시 실행하세요."
fi
sdk=$(xcrun --sdk macosx --show-sdk-version)
(( ${sdk%%.*} >= 14 )) || fail "소프트웨어 업데이트에서 Command Line Tools를 업데이트하세요."
arch=$(uname -m)
if [[ $(sysctl -n hw.optional.arm64 2>/dev/null || true) == 1 ]]; then arch=arm64; fi
case "$arch" in arm64|x86_64) ;; *) fail "지원하지 않는 CPU입니다." ;; esac

mkdir -p "$dest"
work=$(mktemp -d "$dest/.roaming-build.XXXXXXXX")
backup=""
cleanup() {
  if [[ -n "$backup" && -d "$backup" && ! -e "$target" ]]; then
    mv "$backup" "$target" || echo "이전 앱 위치: $backup" >&2
  fi
  # Only remove this run's private build directory.
  if [[ "$work" == "$dest/.roaming-build."* ]]; then rm -rf -- "$work"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

echo '[2/4] GitHub에서 1.2.1 소스 가져오기'
src="$work/source"
git init -q "$src"
GIT_TERMINAL_PROMPT=0 git -C "$src" fetch -q --depth=1 --no-tags "$repo" "$revision" ||
  fail "GitHub 접속을 확인한 후 다시 실행하세요."
[[ $(git -C "$src" rev-parse FETCH_HEAD) == "$revision" ]] || fail "소스 버전이 일치하지 않습니다."
git -C "$src" checkout -q "$revision" -- Sources Info.plist Resources/AppIcon.icns
echo "[3/4] $arch 빌드 및 로컬 서명 (처음에는 몇 분 걸릴 수 있습니다)"
app="$work/$name"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$src/Info.plist" "$app/Contents/"
cp "$src/Resources/AppIcon.icns" "$app/Contents/Resources/"
/usr/libexec/PlistBuddy -c 'Set :CFBundleName Roaming Monitor Local' "$app/Contents/Info.plist"
xcrun --sdk macosx swiftc -target "$arch-apple-macos14.0" -O -whole-module-optimization \
  -module-cache-path "$work/cache" "$src"/Sources/*.swift -o "$app/Contents/MacOS/RoamingMonitor"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo '[4/4] 사용자 응용 프로그램 폴더에 설치'
check_target
if [[ -e "$target" ]]; then
  mkdir -p "$folder"
  backup="$(mktemp -d "$folder/$(date +%Y%m%d-%H%M%S).XXXXXXXX")/$name"
  mv "$target" "$backup"
  echo "이전 앱 백업: $backup"
fi
mv "$app" "$target"
echo "설치 완료: $target"
if [[ "$launch" == yes ]]; then
  open -n "$target" || fail "앱을 설치했지만 열지 못했습니다. Finder에서 설치 위치를 확인하세요."
fi
