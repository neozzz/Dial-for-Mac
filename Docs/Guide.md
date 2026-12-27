# Getting started with Dial

[Overview](../README.md) · [Русский](Guide.ru.md)

## Verify the download

Download the universal ZIP and matching .sha256 file from the same [release](https://github.com/neozzz/Dial-for-Mac/releases). For version 0.1.0, open Terminal and run

```sh
cd ~/Downloads
shasum -a 256 -c Dial-0.1.0-macOS-universal.zip.sha256
```

Expect **OK**. Stop if the checksum differs. A checksum detects a mismatched file but cannot establish who published it. This release has a local ad hoc signature and no Developer ID or Apple notarization. If macOS cannot verify the developer, review [Apple’s opening guidance](https://support.apple.com/en-us/102445) or [build from reviewed source](Development.md). Keep Gatekeeper enabled. Never ignore a malware warning.

Extract the ZIP, put Dial.app in Applications and open it there. Closing Settings leaves the menu bar utility running. For manual updates, quit Dial first, replace the app and reopen it. Permission prompts may recur. To uninstall, choose **Quit Dial**, remove permissions and move the app to Trash. Local preferences remain on the Mac.

## Pair and check

1. Turn on Bluetooth. Remove the Dial’s base and check both AAA batteries and the insulating tab.
2. Hold the small pairing button until the light flashes. Choose **Surface Dial → Connect** in Bluetooth settings.
3. In Dial, open **Settings → Setup** and enable Dial. Turn the knob and watch the preview. Wake a sleeping Dial by pressing or turning it.
4. If input is blocked, review Input Monitoring in macOS Privacy & Security. To send shortcuts and other simulated input, review Accessibility. Quit and reopen Dial after changes.

## Updates

In builds from source after v0.1.0, choose **Check for Updates…** in the Dial menu or **Check now** in **Settings → Setup**. Enable **Check for updates automatically** to check daily while Dial runs. The first check runs when enabled unless there is a recent result. Failed background checks retry after an hour. Automatic checks are off by default.

When a newer stable release is available, select **Install Update…** in Setup or **Install Dial…** in the menu bar. Confirm **Install and Restart**. Dial downloads the ZIP and its detached signature, verifies both the archive and the app, and restarts in place. Settings and profiles stay in macOS preferences. Background checks never install anything.

The original v0.1.0 download lacks this updater. Install a build with the updater manually once. Only newer releases with a matching signature can be installed in the app. If the signature is missing or invalid, stop and wait for a corrected release. If the current folder is read-only, move Dial to a writable Applications folder. macOS may ask you to review Input Monitoring, Accessibility or login settings after a replacement.

## Launch at login

In builds from source after v0.1.0, move Dial.app to Applications and open it there. Turn on **Settings → Setup → Launch at login** or choose **Launch at login** from the Dial menu in the menu bar. A checkmark means automatic launch is enabled. If prompted, allow Dial in Login Items in System Settings. At your next login, Dial starts in the menu bar. Turn the switch off to stop future automatic launches.

## Choose a theme

In builds from source after v0.1.0, open **Settings → Setup → Theme** or **Dial → Theme** in the menu bar. **System** follows macOS automatically. **Light** and **Dark** apply to Dial only. The choice applies to all profiles and persists after restarting.

## Make a profile

Click **+** above Profiles, choose an installed app, then open **Gestures**. New profiles copy Default without its shortcut library. The **… → Duplicate** command copies shortcuts too. Switch to the target app before testing. Apps with no matching profile use Default.

For example, open a browser profile and map left and right to Back and Forward. In another profile, click **+** beside Keyboard shortcuts and record a combination that already works from the keyboard. Save it, then use **Name & icon** and **Action feedback**. Assign it to a gesture or add it to the wheel. The pencil edits a shortcut, and the circular arrows record new keys.

In **Radial menu**, set the opening delay and choose whether the menu opens during the hold or on release. Click a gap to add, right-click an icon to edit, or drag two icons to swap. Preview mode runs no actions. In the live wheel, turn to highlight and press to confirm.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Three flashes, then nothing | Check for a previously paired nearby host, disconnect there, check batteries and pair again. |
| Connected but gestures do nothing | Quit other Dial utilities. Check Input Monitoring and Enable Dial, then relaunch. |
| Wrong action | Check the active profile in the menu bar. Some commands depend on keyboard layout or app support. |
| No change in volume | Turn off silent testing. Check whether the output responds to the Mac volume keys. Some displays and audio interfaces require hardware volume controls. |
| Volume changes without a system indicator | The optional macOS indicator may be unavailable. Dial can still adjust supported outputs. |
| No vibration | Enable Haptics, click Test and wake the Dial within ten seconds if prompted. Check Settings → Action feedback or the shortcut’s pencil. With snapping enabled, cross a volume mark. |
| Another utility cannot see the Dial | Quit Dial. Pausing actions keeps the device open. |

Built-in Help is available from the menu bar or **Settings → Help**.
