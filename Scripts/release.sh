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
cmp ../UpdatePublicKey.txt "$app/Contents/Resources/UpdatePublicKey.txt"
for lang in en ru de es fr; do test -s "$app/Contents/Resources/$lang.lproj/Localizable.strings"; done
# A rebuild with the same version must never inherit the previous ZIP's signature.
if [[ -f "$archive.sig" ]]; then mv "$archive.sig" "$check/previous.sig"; fi
mv "$check/$archive" .
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
if [[ -f "$HOME/Library/Application Support/Dial Release Signing/ed25519.key" ]]; then
  (cd .. && swift Scripts/sign-update.swift "dist/$archive")
else
  echo "Before publishing, sign the exact ZIP on the release Mac and attach its .sig file."
fi
