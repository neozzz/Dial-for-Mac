#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=0.1.0
target=14.0
sdk=$(xcrun --sdk macosx --show-sdk-path)
case "${1:-native}" in
  native) archs=("$(uname -m)"); output="$PWD" ;;
  --universal) archs=(arm64 x86_64); output="$PWD/dist" ;;
  *) echo "Usage: ./build.sh [--universal]" >&2; exit 2 ;;
esac
mkdir -p .build "$output"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/Dial.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
parts=()
for arch in "${archs[@]}"; do
  echo "Building Dial $version ($arch)"
  xcrun swiftc -O -whole-module-optimization -module-name Dial -sdk "$sdk" \
    -target "$arch-apple-macosx$target" Sources/Dial/*.swift -o "$stage/$arch"
  parts+=("$stage/$arch")
done
xcrun lipo -create "${parts[@]}" -output "$contents/MacOS/Dial"
for arch in "${archs[@]}"; do
  xcrun lipo "$contents/MacOS/Dial" -verify_arch "$arch"
done
export COPYFILE_DISABLE=1
for catalog in Sources/Dial/Resources/*.lproj; do
  plutil -lint "$catalog/Localizable.strings"
  mkdir -p "$contents/Resources/$(basename "$catalog")"
  cp "$catalog/Localizable.strings" "$contents/Resources/$(basename "$catalog")/"
done
cp Artwork/Dial.icns LICENSE NOTICE UpdatePublicKey.txt "$contents/Resources/"
cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>Dial</string>
<key>CFBundleExecutable</key><string>Dial</string>
<key>CFBundleIconFile</key><string>Dial.icns</string>
<key>CFBundleIdentifier</key><string>io.github.neozzz.Dial</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>$target</string>
<key>LSUIElement</key><true/>
<key>NSHumanReadableCopyright</key><string>© 2026 neozzz. MIT License.</string>
</dict></plist>
PLIST
plutil -lint "$contents/Info.plist"
xattr -dr com.apple.FinderInfo "$app" 2>/dev/null || true
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --all-architectures --strict "$app"
if [[ -e "$output/Dial.app" ]]; then
  mv "$output/Dial.app" "$stage/previous.app"
fi
if ! mv "$app" "$output/Dial.app"; then
  [[ ! -e "$stage/previous.app" ]] || mv "$stage/previous.app" "$output/Dial.app"
  exit 1
fi
# Synced folders may attach Finder metadata when the bundle moves.
xattr -dr com.apple.FinderInfo "$output/Dial.app" 2>/dev/null || true
codesign --verify --all-architectures --strict "$output/Dial.app"
echo "Built $output/Dial.app"
