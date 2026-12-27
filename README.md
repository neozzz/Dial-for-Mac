<p align="center"><img src="Artwork/Dial.png" width="136" height="136" alt="Dial for Mac"></p>

# Dial for Mac

Turn a Microsoft Surface Dial into a volume knob, media controller and shortcut wheel for macOS. Dial lives in the menu bar and switches profiles as you move between apps.

**[Download a release](https://github.com/neozzz/Dial-for-Mac/releases)** · [Quick start](Docs/Guide.md) · [Инструкция на русском](Docs/Guide.ru.md) · [Build and test](Docs/Development.md) · [MIT license](LICENSE)

| Radial menu · Dark | Volume settings · Light |
| :---: | :---: |
| ![Radial menu with four media controls and a close button](Docs/Images/Radial.png) | ![Logarithmic volume curve with half-segment snapping](Docs/Images/Volume.png) |

## Try it

| Gesture | Default result |
| --- | --- |
| Turn left or right | Lower or raise the volume |
| Press | Play or pause |
| Press and turn | Previous or next track |
| Hold for 0.55 seconds | Open the radial menu at the pointer |
| Turn in the menu, then press | Select and run an action |
| Hold again or choose × | Close the menu |

Set a comfortable volume before testing. In **Settings → Volume**, try silent testing to tune the curve without changing the Mac’s output.

## Install

Requires a Bluetooth Surface Dial and macOS 14 or newer. The universal build contains Apple silicon and Intel code. Intel and macOS 14 hardware testing is still needed.

1. In Releases, choose the **macOS-universal.zip** asset. GitHub’s source archives contain the code.
2. Check the [download and signing notes](Docs/Guide.md#verify-the-download). The initial build is ad hoc signed and has no Apple notarization. macOS may block it. You can also [build locally](Docs/Development.md).
3. Unzip, move **Dial.app** to Applications and open it. Use the menu bar icon to reopen Settings.
4. Pair the Dial in **System Settings → Bluetooth**. Check **Privacy & Security → Input Monitoring** if gestures are blocked. Keyboard shortcuts require **Accessibility**. Grant access only to a build you trust.

## Make it yours

- **Profiles** — keep volume controls as the default. Add a browser profile with Back and Forward or map a drawing app’s brush shortcuts to rotation.
- **Radial menu** — add actions between icons, swap them by dragging, and customize labels and SF Symbols. The close button stays at the bottom.
- **Feedback** — choose up to three pulses, change the interval or turn vibration off. Standard actions share rules. Each recorded shortcut has its own settings.
- **Volume** — adjust sensitivity, acceleration, linear or logarithmic response, and snapping to full or half segments.
- **Launch at login** — enable it in the Dial menu or **Settings → Setup** to start quietly in the menu bar. Available in the source build after v0.1.0.
- **Theme** — choose System, Light or Dark in **Settings → Setup** or the menu bar’s **Theme** submenu. Available in the source build after v0.1.0.
- **Languages** — English, Russian, German, Spanish and French. The primary system language is used when supported.

## Privacy and limitations

Dial reads the paired device through IOKit and uses the foreground app’s bundle identifier to pick a profile. Profile settings and recorded key combinations stay in local macOS preferences. Dial has no analytics or accounts. In builds from source after v0.1.0, **Check for Updates…** contacts the public GitHub Releases API. You can opt into daily checks in **Settings → Setup**. GitHub receives ordinary connection metadata such as your IP address. Dial sends no profiles, gestures or shortcuts. Select **Install Update…** and confirm to download a signed release and restart Dial. Background checks never trigger installation. The public v0.1.0 build predates this feature. Avoid recording sensitive keystrokes.

Dial requests exclusive access to the device. Quit from the menu bar before using another Dial utility. Volume support depends on the output device. The optional volume indicator uses a private macOS interface that can change between releases. See [troubleshooting](Docs/Guide.md#troubleshooting).

## Credits and license

Independent project by **neozzz**. Microsoft and Apple do not sponsor or endorse this project. [mac-dial](https://github.com/andreasjhkarlsson/mac-dial) and [surface-dial-rust](https://github.com/Dicklesworthstone/surface-dial-rust) were useful references. Dial builds with system frameworks and no external package dependencies. See [trademarks and acknowledgments](NOTICE). The linked projects retain their own licenses.

Use, modify and distribute the project under the [MIT license](LICENSE). Keep the copyright and permission notice with copies or substantial portions. Contributions are welcome. See the [development guide](Docs/Development.md).
