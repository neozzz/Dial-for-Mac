#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh --universal
cd dist
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Dial.app/Contents/Info.plist)
archive="Dial-$version-macOS-universal.zip"
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
ditto -c -k --norsrc --keepParent Dial.app "$check/$archive"
ditto -x -k "$check/$archive" "$check/expanded"
app="$check/expanded/Dial.app"
codesign --verify --strict --all-architectures "$app"
for arch in arm64 x86_64; do
  xcrun lipo "$app/Contents/MacOS/Dial" -verify_arch "$arch"
done
test -x "$app/Contents/MacOS/Dial"
test -s "$app/Contents/Resources/Dial.icns"
test -s "$app/Contents/Resources/LICENSE"
test -s "$app/Contents/Resources/NOTICE"
for lang in en ru de es fr; do test -s "$app/Contents/Resources/$lang.lproj/Localizable.strings"; done
mv "$check/$archive" .
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
