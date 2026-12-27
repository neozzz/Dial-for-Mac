import SwiftUI

struct DialHelp: View {
    var body: some View {
        Section {
            topic("Pair Surface Dial with your Mac", [
                "Turn on Bluetooth in System Settings. Remove the bottom cover of the Dial and check both AAA batteries. Remove the battery tab if present.",
                "Hold the small button beside the batteries until the light flashes. In Bluetooth settings, find Surface Dial and click Connect.",
                "In Setup, turn on Enable Dial. Turn the Dial and check the preview at the top of this window."
            ], link:("Bluetooth settings","com.apple.BluetoothSettings"))
            topic("Allow Dial to read gestures", [
                "If macOS blocks input, open Input Monitoring and allow Dial. Quit Dial from the menu bar, then reopen it."
            ], link:("Input Monitoring","com.apple.preference.security?Privacy_ListenEvent"))
        } header: {
            Label(tr("Connecting Dial"),systemImage:"antenna.radiowaves.left.and.right")
        }
        Section {
            topic("Create and use an app profile", [
                "Default applies to apps without a profile. Show the sidebar, click + at the top and choose an app. To copy an existing setup, use the profile’s … menu and choose Duplicate.",
                "In Gestures, choose an action for each gesture. Click the gesture icon to preview it. Bring the target app to the front to test it. The Dial menu bar icon shows the active profile."
            ])
            topic("Record a keyboard shortcut", [
                "In the profile, click + beside Keyboard shortcuts. Press the keys, save, then choose a name and icon. Assign the shortcut in Gestures or add it to the radial menu."
            ])
            topic("Customize the radial menu", [
                "In Gestures, assign Show radial menu to Long press. In Radial menu, set the hold duration and choose whether to open while holding or on release.",
                "Click + between icons to add an action. Drag one icon onto another to swap them. Right-click to edit. Turn the Dial to select, press to confirm or hold to cancel."
            ])
        } header: {
            Label(tr("Profiles"),systemImage:"square.stack")
        }
        Section {
            topic("The light flashes three times and stops", [
                "Dial is paired with another nearby device. Forget Surface Dial in that device’s Bluetooth settings, then pair it with this Mac."
            ], link:("Bluetooth settings","com.apple.BluetoothSettings"))
            topic("No light or no connection", [
                "Check battery polarity. If the light stays off after holding the pairing button for 10 seconds, replace both AAA batteries.",
                "If Dial is already paired, press or turn it to wake it. Check Bluetooth and close other apps that use Dial. Reopen Dial and check the status in the toolbar."
            ])
            topic("Shortcuts do not work", [
                "Allow Dial in Accessibility so it can send keystrokes. Check that the shortcut works on the keyboard in the target app and is assigned in its active profile."
            ], link:("Accessibility","com.apple.preference.security?Privacy_Accessibility"))
            topic("Volume does not change", [
                "Check the turn actions in the active profile. In Volume, turn off Test Dial silently. Try the Mac volume keys. If they also fail, check the selected audio output."
            ])
            topic("No vibration", [
                "Enable Haptics and click Test. Check standard actions in Settings → Action feedback. For a shortcut, click its pencil in the profile. With volume snapping, turn past a volume mark."
            ])
        } header: {
            Label(tr("Troubleshooting"),systemImage:"wrench.and.screwdriver")
        }
    }

    private func topic(_ title:String, _ steps:[String], link:(String,String)? = nil) -> some View {
        DisclosureRow(title:tr(title)) {
            VStack(alignment:.leading,spacing:10) {
                ForEach(steps.indices,id:\.self) { i in
                    HStack(alignment:.firstTextBaseline,spacing:8) {
                        if steps.count > 1 {
                            Text("\(i+1).").monospacedDigit().foregroundStyle(.secondary)
                        }
                        Text(tr(steps[i])).fixedSize(horizontal:false,vertical:true)
                    }
                }
                if let (label,path) = link, let url = URL(string:"x-apple.systempreferences:" + path) {
                    Link(destination:url) {
                        Label(tr(label),systemImage:"arrow.up.forward.square")
                    }.buttonHint(tr("Open this pane in System Settings."))
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
        } accessory: { EmptyView() }
    }
}
