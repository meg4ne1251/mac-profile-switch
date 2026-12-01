#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/.build"
mkdir -p "$build"
stage="$(mktemp -d "$build/stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
app="$stage/Mac Profile Switch.app"

mkdir -p "$app/Contents/MacOS"
cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
xcrun swiftc -swift-version 6 -warnings-as-errors -O \
    -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$build/module-cache" \
    "$root"/Sources/*.swift -o "$app/Contents/MacOS/MacProfileSwitch"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto "$app" "$build/Mac Profile Switch.app"
printf '%s\n' "$build/Mac Profile Switch.app"
