#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
work=$(mktemp -d "$PWD/.build/checks.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R Sources/Dial/Resources/*.lproj "$work/"
swiftc Sources/Dial/Localization.swift Tests/Localization/main.swift -o "$work/languages"
"$work/languages"
# Compile the app types without starting the menu bar app or opening the HID device.
sed '/^let app = NSApplication.shared/,$d' Sources/Dial/main.swift > "$work/Controller.swift"
sources=("$work/Controller.swift")
for file in Sources/Dial/*.swift; do
  [[ "$file" == Sources/Dial/main.swift ]] || sources+=("$file")
done
run_test() {
  swiftc "${sources[@]}" "$1" -o "$work/$2"
  "$work/$2"
}
run_test Tests/main.swift core
if [[ "${1:-}" == --ui ]]; then
  ./Tests/Installer/run.sh --launch
else
  ./Tests/Installer/run.sh
fi
if [[ "${1:-}" == --ui ]]; then
  run_test Tests/Radial/main.swift radial
  run_test Tests/Hold/main.swift hold
fi
