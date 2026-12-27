# Building Dial for Mac

Use a Mac with Xcode 26 or newer or matching Command Line Tools. The macOS 26 SDK provides the glass APIs. The deployment target is macOS 14. The app uses system frameworks only.

From the repository root, run

```sh
xcrun --show-sdk-version
./build.sh
open Dial.app
```

Quit any existing copy before running another. This command replaces the local Dial.app. The script compiles for the host, copies the five localization catalogs and icon, creates Info.plist and signs the bundle locally. Use this bundle for permission testing. The Swift package is also available for browsing the source in Xcode.

## Checks

```sh
./Scripts/test.sh
./Scripts/test.sh --ui
```

The first command checks translations and core behavior using synthetic reports. The second includes AppKit window tests and needs a logged-in desktop. For UI changes, inspect the running window in light and dark modes, scroll through the changed tabs, resize to the minimum and check long translated labels. Verify pairing, sleep and wake, actual pulses, volume and app switching on hardware. Automated tests cannot establish Bluetooth or audio compatibility.

## Source map

- `Sources/Dial/main.swift` coordinates the menu bar, active profile and actions.
- `Input.swift`, `Haptics.swift` and `Volume.swift` handle device reports, tactile feedback and audio.
- `Actions.swift` and `Radial.swift` define actions and the wheel.
- `Preferences.swift`, `WindowToolbar.swift`, `Scrollbars.swift` and `Help.swift` implement the settings experience.
- `Localization.swift` and `Resources/*.lproj` contain language selection and translations.

To redraw the icon, run `swift Scripts/icon.swift` then `iconutil -c icns .build/Dial.iconset -o Artwork/Dial.icns`. Commit both artwork files.

## Releases

Update the version and build number in build.sh and examples in the guides. Run `./Scripts/release.sh`. It builds both architectures, extracts the ZIP, checks signatures and resources, and writes a matching SHA-256 file in dist. Test the extracted app on a separate Mac before recommending a release.

Push a matching tag such as `v0.1.0` to create a draft GitHub release. Check the two assets and release notes before publishing. The workflow uses an ad hoc signature. For a Developer ID release, set SIGN_IDENTITY locally to a valid Developer ID Application identity when running the script. Follow [Apple’s notarization instructions](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), staple the ticket to the app, repackage and regenerate the checksum. Replace the draft assets and update its signing notes. Keep signing keys and credentials out of Git.

When reporting a problem, include the app version, macOS version, processor type, reproduction steps and expected behavior. Redact personal app names and shortcuts from screenshots.
