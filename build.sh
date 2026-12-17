#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
unset SDKROOT
export MACOSX_DEPLOYMENT_TARGET=14.0
name=WeChatSkydiveGuard
temp=$(mktemp -d "${TMPDIR:-/tmp}/$name.XXXXXX")
guard_pid=
cleanup() {
    if [[ -n "$guard_pid" ]]; then
        kill "$guard_pid" 2>/dev/null || true
        wait "$guard_pid" 2>/dev/null || true
    fi
    rm -rf "$temp"
}
trap cleanup EXIT
compile() { xcrun --sdk macosx swiftc -parse-as-library "$@"; }
sources=(SwitchPolicy.swift Guard.swift Desk.swift)

case "${1:-build}" in
    test|smoke)
        compile SwitchPolicy.swift PolicyTests.swift -o "$temp/PolicyTests"
        "$temp/PolicyTests"
        if [[ "$1" = smoke ]]; then
            compile -D FIXTURES "${sources[@]}" -o "$temp/FixtureGuard"
            compile Smoke.swift -o "$temp/Smoke"
            "$temp/FixtureGuard" &
            guard_pid=$!
            sleep 1
            kill -0 "$guard_pid"
            "$temp/Smoke"
        fi
        exit 0
        ;;
    build) dir="$PWD/build" ;;
    install) dir="$HOME/Applications" ;;
    *) echo "Usage: bash build.sh [build|install|test|smoke]" >&2; exit 2 ;;
esac

app="$temp/$name.app"
target="$dir/$name.app"
if [[ -e "$target" ]]; then
    if [[ -L "$target" ]] || [[ "$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist" 2>/dev/null || true)" != org.wechatskydiveguard.app ]]; then
        echo "Refusing to replace unrelated item at $target" >&2; exit 1
    fi
    if pgrep -f "^$target/Contents/MacOS/$name( |$)" >/dev/null; then
        echo '请先从菜单栏退出共存助手，再重新构建。' >&2; exit 1
    fi
fi
mkdir -p "$dir" "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
xcrun --sdk macosx swift Icon.swift "$temp/AppIcon.iconset"
iconutil -c icns "$temp/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
compile -O "${sources[@]}" -o "$app/Contents/MacOS/$name"
codesign --force -s - --timestamp=none "$app"
codesign --verify --strict "$app"
if [[ -e "$target" ]]; then mv "$target" "$temp/old.app"; fi
if ! mv "$app" "$target"; then
    if [[ -e "$temp/old.app" ]]; then mv "$temp/old.app" "$target"; fi
    exit 1
fi
echo "$target"
if [[ "${1:-}" = install ]]; then open "$target" --args --window; fi
