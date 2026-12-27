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

Push a matching tag such as `v0.1.0` to create a draft GitHub release. Check the assets and release notes, then sign the final ZIP as described below before publishing. The workflow uses an ad hoc signature. For a Developer ID release, set SIGN_IDENTITY locally to a valid Developer ID Application identity when running the script. Follow [Apple’s notarization instructions](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), staple the ticket to the app, repackage and regenerate the checksum. Replace the draft assets and update its signing notes. Keep signing keys and credentials out of Git.

### Signing in-app updates

Dial pins the Ed25519 public key from `UpdatePublicKey.txt`. The detached 64-byte signature covers the exact ZIP. This is separate from Apple code signing and notarization. The signing Mac keeps the private key in `~/Library/Application Support/Dial Release Signing/ed25519.key`. Keep a secure backup outside the checkout. Never put that key into Git, a release or a build log.

The local release script signs when the matching key is available. GitHub Actions creates an unsigned draft for review. Download the draft ZIP and its checksum to a trusted release Mac, verify the build and its contents, then run from the project root (substitute the actual tag and path)

```sh
swift Scripts/sign-update.swift ~/Downloads/Dial-0.1.1-macOS-universal.zip
```

Attach the resulting `.zip.sig` file next to the identical ZIP and checksum before publishing. Re-sign if any byte changes. Never sign an untrusted artifact. The app expects the exact name `Dial-X.Y.Z-macOS-universal.zip` at tag `vX.Y.Z`, the original bundle identifier and a matching numeric version. It rejects unsigned releases, mismatched versions and downgrades. The updater requires a writable parent folder. It swaps bundles atomically and rolls back if Launch Services rejects the replacement.

The replacement must include the same public key so that the next update can be verified. Dial checks the launched app’s path and keeps the backup for one second to catch immediate exits. Later crashes do not trigger rollback.

For a separate fork, point release URLs to your own repository and use a separate signing identity. The initialization command `swift Scripts/sign-update.swift --init` refuses to overwrite an existing key or public file. Existing clients cannot trust a new key without a trusted migration. Run `./Tests/Installer/run.sh --launch` to test download fixtures, signature validation, replacement, rollback and launching a disposable app.

## Profile recovery

Dial loads saved profiles individually. If a record cannot be decoded or its identifier is invalid or duplicated, Dial keeps the original data locally in `profilesBeforeRecovery` in macOS preferences. This backup may contain app paths and shortcut definitions. Do not include it in public bug reports.

When reporting a problem, include the app version, macOS version, processor type, reproduction steps and expected behavior. Redact personal app names and shortcuts from screenshots.
