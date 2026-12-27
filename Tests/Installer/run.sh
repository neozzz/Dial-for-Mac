#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/new/Dial.app/Contents/MacOS" "$work/Dial.app/Contents/Resources"
touch "$work/Dial.app/old"
cat > "$work/fixture.swift" <<'SWIFT'
import AppKit
let app = NSApplication.shared
let url = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("started")
try Data().write(to:url)
DispatchQueue.main.asyncAfter(deadline:.now()+0.8) { app.terminate(nil) }
app.run()
SWIFT
contents="$work/new/Dial.app/Contents"
swiftc "$work/fixture.swift" -o "$contents/MacOS/Dial"
cat > "$contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.neozzz.Dial</string>
<key>CFBundleExecutable</key><string>Dial</string>
<key>CFBundleShortVersionString</key><string>1.2.3</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
cp "$contents/Info.plist" "$work/Dial.app/Contents/"
codesign --force --sign - "$work/new/Dial.app"
ditto -c -k --norsrc --keepParent "$work/new/Dial.app" "$work/fixture.zip"
sed '/^final class UpdateChecker/,$d' Sources/Dial/Updates.swift > "$work/GitHubRelease.swift"
swiftc Sources/Dial/UpdateInstaller.swift "$work/GitHubRelease.swift" Tests/Installer/InstallerTest.swift -o "$work/check"
"$work/check" "$work" "$@"
