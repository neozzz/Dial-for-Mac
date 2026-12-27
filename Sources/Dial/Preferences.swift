import SwiftUI

// Keep the native disclosure triangle and give only the title its tap target.
struct DisclosureRow<Content: View, Accessory: View>: View {
    private final class Expansion: ObservableObject {
        @Published var open = false
    }
    @StateObject private var expansion = Expansion()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    var hint = ""
    @ViewBuilder let content: () -> Content
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        DisclosureGroup(isExpanded:$expansion.open,content:content) {
            HStack {
                Text(title)
                    .fixedSize(horizontal:false,vertical:true)
                    .buttonHint(hint)
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .default) { expansion.open.toggle() }
                    }
                accessory()
            }
        }
    }
}

struct Preferences: View {
    @ObservedObject var model: Controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let sidebarWidth: CGFloat = 210
    static let minimumSize = NSSize(width:sidebarWidth + 1 + 549,height:620)

    var body: some View {
        HStack(spacing:0) {
            HStack(spacing:0) {
                List(selection:$model.selected) {
                    Section(tr("Profiles")) {
                        ForEach(model.profiles) { profile in
                            ProfileRow(model:model,profile:profile).tag(profile.id)
                        }
                    }
                }
                .listStyle(.sidebar)
                .frame(width:Self.sidebarWidth)
                .background(.bar,ignoresSafeAreaEdges:.top)
                Divider().ignoresSafeArea(edges:.top)
            }
            .fixedSize(horizontal:true,vertical:false)
            .frame(width:model.sidebarVisible ? Self.sidebarWidth + 1 : 0,alignment:.trailing)
            .allowsHitTesting(model.sidebarVisible)
            .accessibilityHidden(!model.sidebarVisible)
            VStack(spacing:0) {
                PinnedPreview(model:model,profile:model.previewProfile)
                if let profile = model.profiles.first(where:{$0.id == model.selected}) {
                    Editor(model:model,profile:model.binding(for:profile)).id(profile.id)
                } else {
                    GlobalSettings(model:model)
                }
            }.frame(minWidth:0,maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .background(alignment:.top) {
                Rectangle().fill(.primary.opacity(0.045))
                    .frame(height:model.headerHighlight).offset(y:-model.headerHighlight)
                    .allowsHitTesting(false)
            }
        }.id(AppLanguage.current)
        .frame(minWidth:Self.minimumSize.width,alignment:.leading)
        .environment(\.locale,Locale(identifier:AppLanguage.current.rawValue))
        .animation(reduceMotion ? nil : .easeInOut(duration:0.25),value:model.sidebarVisible)
        .overlay(alignment:.topTrailing) {
            GeometryReader { area in
                HStack(spacing:12) {
                    HStack(spacing:5) {
                        Text(model.selected == nil ? tr("Settings") : model.previewProfile.displayName)
                            .font(.title2.bold()).lineLimit(1).truncationMode(.tail)
                            .accessibilityAddTraits(.isHeader)
                        if model.selected == "*" {
                            InfoHint(text:tr("Used for every app without its own profile."))
                        }
                    }
                    Spacer(minLength:0)
                    ConnectionStatus(model:model).fixedSize()
                }
                .padding(.leading,model.sidebarVisible ? Self.sidebarWidth + 20 : 138)
                .animation(reduceMotion ? nil : .easeInOut(duration:0.25),value:model.sidebarVisible)
                .padding(.trailing,52)
                .frame(height:area.safeAreaInsets.top)
                .offset(y:-area.safeAreaInsets.top)
            }.allowsHitTesting(false)
        }
    }
}

private struct ProfileRow: View {
    @ObservedObject var model: Controller
    let profile: Profile
    private final class RowState: ObservableObject {
        @Published var hovering = false
        @Published var confirmingRemoval = false
    }
    @StateObject private var state = RowState()
    @ViewBuilder private var commands: some View {
        Button(tr("Duplicate")) { model.duplicate(profile) }
        Divider()
        Button(tr("Remove Profile"),role:.destructive) { state.confirmingRemoval = true }
            .disabled(profile.id == "*")
    }

    var body: some View {
        HStack(spacing:5) {
            Label {
                Text(profile.displayName).lineLimit(1)
            } icon: {
                if profile.id == "*" { Image(systemName:"globe") }
                else { Image(nsImage:NSWorkspace.shared.icon(forFile:profile.path)).resizable().frame(width:20,height:20) }
            }
            Spacer(minLength:0)
            Menu { commands } label: {
                Image(systemName:"ellipsis").frame(width:22,height:22).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(tr("Options for ") + profile.displayName)
            .buttonHint(state.hovering ? tr("Show profile options") : "")
            .opacity(state.hovering ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onHover { state.hovering = $0 }
        .contextMenu { commands }
        .alert(tr("Remove “%@”?",profile.displayName),isPresented:$state.confirmingRemoval) {
            Button(tr("Cancel"),role:.cancel) {}
            Button(tr("Remove"),role:.destructive) { model.removeProfile(profile.id) }
        } message: {
            Text(tr("All settings and shortcuts for this profile will be deleted. This cannot be undone."))
        }
    }
}

struct PinnedPreview: View {
    @ObservedObject var model: Controller
    let profile: Profile
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            GroupBox {
                HStack(spacing:22) {
                    DialFace(model:model)
                    VStack(alignment:.leading,spacing:6) {
                        Label(model.last.title,systemImage:model.last.icon).foregroundStyle(.secondary)
                        let action = profile.map[model.last] ?? Action.none
                        Text(profile.title(action)).font(.title2.bold()).lineLimit(2)
                            .help(profile.title(action))
                        Text(model.selected == nil ? tr("Previewing ") + profile.displayName + tr(" · Settings apply to all profiles.") : tr("Click a gesture icon to preview it without triggering the action."))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(3).fixedSize(horizontal:false,vertical:true)
                    }
                    Spacer(minLength:0)
                }.padding(.horizontal,12).padding(.vertical,6)
            }
        }.padding(.horizontal,20).padding(.top,16).padding(.bottom,12)
        .fixedSize(horizontal:false,vertical:true)
    }
}

enum SettingsTab: String, CaseIterable {
    case volume = "Volume", haptics = "Haptics", feedback = "Action feedback", setup = "Setup", help = "Help"
}

struct GlobalSettings: View {
    @ObservedObject var model: Controller
    var body: some View {
        VStack(spacing:0) {
            Picker(tr("Settings tab"),selection:$model.settingsTab) {
                ForEach(SettingsTab.allCases,id:\.self) { tab in Text(tr(tab.rawValue)).tag(tab) }
            }.pickerStyle(.segmented).labelsHidden()
                .segmentHints([
                    tr("Adjust the volume curve, rotation sensitivity and step size."),
                    tr("Set the default vibration pattern and interval."),
                    tr("Set vibrations for individual actions and events."),
                    tr("Enable Dial and check Bluetooth and permissions."),
                    tr("Connect Dial, set up profiles and solve common problems.")
                ])
                .padding(.horizontal,20).padding(.bottom,12)
            Divider()
            Form {
                switch model.settingsTab {
                case .volume:
                    VolumeSettings(haptics:model.input.haptics,model:model)
                case .haptics:
                    HapticSettings(haptics:model.input.haptics)
                case .feedback:
                    StandardFeedback(haptics:model.input.haptics)
                case .help:
                    DialHelp()
                case .setup:
                    Section {
                        LabeledContent(tr("Language")) {
                            Picker(tr("Language"),selection:$model.language) {
                                ForEach(AppLanguage.allCases,id:\.self) { language in
                                    Text(language.title).tag(language)
                                }
                            }.labelsHidden().fixedSize()
                                .buttonHint(tr("Use the system language or choose a language for Dial."))
                        }
                        LabeledContent(tr("Theme")) {
                            Picker(tr("Theme"),selection:$model.theme) {
                                ForEach(AppTheme.allCases,id:\.self) { theme in
                                    Text(theme.title).tag(theme)
                                }
                            }.pickerStyle(.segmented).labelsHidden()
                                .segmentHints([
                                    tr("Follow the macOS appearance automatically."),
                                    tr("Always use the light theme in Dial."),
                                    tr("Always use the dark theme in Dial.")
                                ])
                        }
                        LabeledContent(tr("Enable Dial")) {
                            Toggle(tr("Enable Dial"),isOn:$model.enabled).toggleStyle(.switch).controlSize(.small)
                                .labelsHidden()
                                .buttonHint(tr("Pause or resume Dial controls for all profiles."))
                        }
                        LoginItemRow(item:model.loginItem)
                        UpdateSettings(updates:model.updates)
                        Link(tr("Bluetooth settings"),destination:URL(string:"x-apple.systempreferences:com.apple.BluetoothSettings")!)
                        Link(tr("Input Monitoring"),destination:URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
                        Link(tr("Accessibility"),destination:URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    } header: {
                        SectionTitle(tr("Setup"),tr("Enable Dial controls all profiles. Pair your Dial in Bluetooth settings. Allow Input Monitoring for Dial input and Accessibility to send keyboard shortcuts."))
                    }
                }
            }.formStyle(.grouped).clipped().id(model.settingsTab)
        }
    }
}

enum ProfileTab: String, CaseIterable {
    case gestures = "Gestures", radial = "Radial menu"
}

// A single candidate and delay prevent neighbouring icons from racing to show help.
extension View {
    // Match the native picker's equal-width segments without intercepting clicks.
    func segmentHints(_ descriptions:[String]) -> some View {
        overlay {
            HStack(spacing:0) {
                ForEach(descriptions.indices,id:\.self) { index in
                    HoverHint(trigger:.button,text:descriptions[index])
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }.allowsHitTesting(false)
        }
    }

    func buttonHint(_ description:String) -> some View {
        overlay {
            if !description.isEmpty {
                HoverHint(trigger:.button,text:description).allowsHitTesting(false)
            }
        }
        .accessibilityHint(description)
    }
}

struct HoverHint: NSViewRepresentable {
    enum Trigger: TimeInterval {
        case info = 0.23
        case button = 0.70
    }
    let trigger: Trigger
    let text: String
    var highlight: IconHighlight? = nil
    func makeNSView(context:Context) -> Anchor { Anchor() }
    func updateNSView(_ view:Anchor,context:Context) {
        if view.text != text || view.trigger != trigger { view.dismiss() }
        view.highlight = highlight
        view.trigger = trigger
        view.text = text
    }
    static func dismantleNSView(_ view:Anchor,coordinator:()) { view.dismiss() }

    final class Anchor: NSView {
        weak var highlight: IconHighlight?
        var trigger = Trigger.button
        var text = ""
        private var tip: NSPopover?
        private static weak var current: Anchor?
        private static var timer: Timer?
        private static var deadline = Date.distantFuture
        private static let anchors = NSHashTable<Anchor>.weakObjects()
        private static var monitor: Any?
        private static var pointer = NSPoint.zero
        private static var lastHardwarePosition = NSPoint.zero

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else {
                Self.anchors.remove(self)
                if Self.anchors.allObjects.isEmpty, let monitor = Self.monitor {
                    NSEvent.removeMonitor(monitor)
                    Self.monitor = nil
                }
                return
            }
            window.acceptsMouseMovedEvents = true
            Self.anchors.add(self)
            guard Self.monitor == nil else { return }
            Self.monitor = NSEvent.addLocalMonitorForEvents(matching:[.mouseMoved,.scrollWheel,.leftMouseDown,.rightMouseDown,.leftMouseDragged]) { event in
                guard (event.type == .mouseMoved || event.type == .scrollWheel), NSEvent.pressedMouseButtons == 0, let owner = event.window else {
                    Self.current?.dismiss()
                    return event
                }
                Self.pointer = owner.convertPoint(toScreen:event.locationInWindow)
                Self.lastHardwarePosition = NSEvent.mouseLocation
                Self.updateHover()
                return event
            }
        }

        private static func updateHover() {
            let actual = NSEvent.mouseLocation
            if actual != lastHardwarePosition {
                pointer = actual
                lastHardwarePosition = actual
            }
            let match = anchors.allObjects.first { view in
                guard !view.text.isEmpty, let window = view.window, window.isVisible, !window.isMiniaturized,
                      window.isKeyWindow || current?.tip?.contentViewController?.view.window?.parent === window,
                      NSApp.modalWindow == nil || NSApp.modalWindow === window,
                      !view.isHiddenOrHasHiddenAncestor else { return false }
                let location = view.convert(window.convertPoint(fromScreen:pointer),from:nil)
                return view.bounds.intersection(view.visibleRect).contains(location)
            }
            if current !== match {
                current?.dismiss()
                guard let match else { return }
                current = match
                match.highlight?.active = true
                deadline = Date().addingTimeInterval(match.trigger.rawValue)
                // Only sample while over an icon. This covers missed exits and window edges.
                let check = Timer(timeInterval:0.05,repeats:true) { _ in Self.updateHover() }
                timer = check
                RunLoop.main.add(check,forMode:.common)
            } else if let match, Date() >= deadline {
                if let tip = match.tip {
                    if !tip.isShown { match.dismiss() }
                } else {
                    match.present()
                }
            }
        }
        override func hitTest(_ point:NSPoint) -> NSView? { nil }
        override func viewWillMove(toWindow newWindow:NSWindow?) { dismiss() }
        func dismiss() {
            if Self.current === self {
                Self.current = nil
                highlight?.active = false
                Self.timer?.invalidate()
                Self.timer = nil
            }
            NotificationCenter.default.removeObserver(self)
            let previous = tip
            tip = nil
            previous?.close()
        }
        @objc private func hideTip(_ note:Notification) { dismiss() }

        // Prefer below the icon. At the sides point inward, and near the bottom flip up.
        private func edge(in window:NSWindow, size:NSSize) -> NSRectEdge {
            let anchor = window.convertToScreen(convert(bounds,to:nil))
            let frame = window.frame.intersection(window.screen?.visibleFrame ?? window.frame)
            let left = anchor.minX - frame.minX
            let right = frame.maxX - anchor.maxX
            let below = anchor.minY - frame.minY
            let above = frame.maxY - anchor.maxY
            if min(anchor.midX - frame.minX, frame.maxX - anchor.midX) < size.width/2 + 16 &&
                max(left,right) > size.width + 32 &&
                min(above,below) > size.height/2 + 12 {
                return left > right ? .minX : .maxX
            }
            return below >= size.height + 32 || below > above ? .minY : .maxY
        }

        private func present() {
            guard tip == nil, !text.isEmpty, let window, window.isVisible,
                  !visibleRect.isEmpty, !isHiddenOrHasHiddenAncestor,
                  NSApp.modalWindow == nil || NSApp.modalWindow === window else { return }
            let width = min(270,ceil((text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:13)]).width)+4)
            let label = Text(text).font(.callout).foregroundStyle(.primary)
                .fixedSize(horizontal:false,vertical:true)
                .frame(width:width,alignment:.leading).fixedSize().padding(12)
            let host = NSHostingController(rootView:label)
            let popover = NSPopover()
            popover.animates = false
            popover.behavior = .applicationDefined
            popover.contentViewController = host
            popover.contentSize = host.view.fittingSize
            tip = popover
            popover.show(relativeTo:bounds,of:self,preferredEdge:edge(in:window,size:popover.contentSize))
            let center = NotificationCenter.default
            for event in [NSWindow.willCloseNotification,NSWindow.willMoveNotification,NSWindow.didResizeNotification] {
                center.addObserver(self,selector:#selector(hideTip(_:)),name:event,object:window)
            }
            center.addObserver(self,selector:#selector(hideTip(_:)),name:NSApplication.didResignActiveNotification,object:nil)
            if let clip = enclosingScrollView?.contentView {
                center.addObserver(self,selector:#selector(hideTip(_:)),name:NSView.boundsDidChangeNotification,object:clip)
            }
        }
    }
}

final class IconHighlight: ObservableObject {
    @Published var active = false
}

private struct IconStyle: ButtonStyle {
    let title: String
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var highlight = IconHighlight()

    func makeBody(configuration:Configuration) -> some View {
        let hovered = enabled && highlight.active
        let pressed = enabled && configuration.isPressed
        let tint = configuration.role == .destructive ? Color(nsColor:.systemRed) : Color.primary
        return configuration.label
            .foregroundStyle(hovered || pressed ? tint : Color.secondary)
            .background(tint.opacity(pressed ? 0.18 : hovered ? 0.095 : 0),
                        in:RoundedRectangle(cornerRadius:6,style:.continuous))
            .opacity(enabled ? 1 : 0.45)
            .animation(reduceMotion ? nil : .easeOut(duration:0.1),value:hovered)
            .background(HoverHint(trigger:.button,text:title,highlight:highlight))
    }
}

private struct ResetCommand: View {
    let hint: String
    let reset: () -> Void
    init(_ hint:String, reset:@escaping () -> Void) {
        self.hint = hint
        self.reset = reset
    }
    var body: some View {
        Button(action:reset) {
            Image(systemName:"arrow.counterclockwise.circle")
                .font(.system(size:16,weight:.regular))
                .frame(width:24,height:24).contentShape(Rectangle())
        }.buttonStyle(IconStyle(title:hint)).accessibilityLabel(hint)
    }
}

private struct SectionTitle: View {
    let title: String
    let hint: String
    init(_ title:String, _ hint:String) {
        self.title = title
        self.hint = hint
    }
    var body: some View {
        HStack(spacing:5) {
            Text(title).lineLimit(1)
            InfoHint(text:hint)
        }
    }
}

private struct InfoHint: View {
    let text: String
    var body: some View {
        Image(systemName:"info.circle")
            .font(.body).foregroundStyle(.secondary)
            .frame(width:18,height:20).contentShape(Rectangle())
            .accessibilityLabel(text).overlay(HoverHint(trigger:.info,text:text))
    }
}

private struct IconCommand: View {
    let symbol: String
    let title: String
    var role: ButtonRole? = nil
    let run: () -> Void
    var body: some View {
        Button(role:role,action:run) {
            Image(systemName:symbol).font(.system(size:15))
                .frame(width:24,height:26).contentShape(Rectangle())
        }.buttonStyle(IconStyle(title:title)).accessibilityLabel(title)
    }
}

struct Editor: View {
    @ObservedObject var model: Controller
    @Binding var profile: Profile
    private var defaults: Profile { profile.id == "*" ? Profile() : model.profiles[0].withoutShortcuts }

    var body: some View {
        VStack(spacing:0) {
            Picker(tr("Profile tab"),selection:$model.profileTab) {
                ForEach(ProfileTab.allCases,id:\.self) { tab in Text(tr(tab.rawValue)).tag(tab) }
            }.pickerStyle(.segmented).labelsHidden()
                .segmentHints([
                    tr("Assign actions to turns, presses and holds."),
                    tr("Customize the radial menu and how it opens.")
                ])
                .padding(.horizontal,20).padding(.bottom,12)
            Divider()
            Form {
                switch model.profileTab {
                case .gestures:
                    gestures
                case .radial:
                    WheelSettings(model:model,profile:$profile,defaultItems:defaults.items)
                    ShortcutLibrary(haptics:model.input.haptics,profile:$profile)
                }
            }.formStyle(.grouped).clipped().id(model.profileTab)
        }
    }

    private var gestures: some View {
        Group {
            Section {
                ForEach(Gesture.allCases,id:\.self) { g in
                    HStack {
                        Button { model.animate(g) } label: {
                            Image(systemName:g.icon).frame(width:24,height:22)
                                .foregroundStyle(model.last == g ? Color.accentColor : Color.secondary)
                        }.buttonStyle(IconStyle(title:tr("Preview ") + g.title)).accessibilityLabel(tr("Preview ") + g.title)
                        LabeledContent(g.title) {
                            Picker(g.title, selection:Binding(get:{profile.map[g] ?? Action.none},set:{profile.map[g] = $0; model.animate(g)})) {
                                ForEach(profile.actions,id:\.self) { Text(profile.title($0)).tag($0) }
                            }
                                .labelsHidden()
                                .buttonHint(tr("Choose the action for this gesture in the current profile."))
                        }
                    }
                }
            } header: {
                HStack {
                    SectionTitle(tr("Gestures"),tr("Choose an action for each gesture. Click a gesture icon to preview it without running the action."))
                    Spacer()
                    ResetCommand(tr("Reset gestures")) { profile.map = defaults.map }.disabled(profile.map == defaults.map)
                }
            }
            ShortcutLibrary(haptics:model.input.haptics,profile:$profile)
        }
    }
}

struct DialFace: View {
    @ObservedObject var model: Controller
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.7)).offset(y:7).shadow(radius:4,y:3)
            Circle().fill(LinearGradient(colors:[.gray,.white,.gray,.white,.gray],startPoint:.leading,endPoint:.trailing)).offset(y:4)
            ZStack {
                Circle().fill(LinearGradient(colors:[Color(white:0.98),Color(white:0.68)],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(Circle().stroke(.white.opacity(0.75)))
                ForEach(0..<36) { n in
                    Capsule().fill(n == 0 ? Color.accentColor : Color.black.opacity(0.22))
                        .frame(width:n == 0 ? 4 : 1,height:n == 0 ? 11 : 4).offset(y:-44).rotationEffect(.degrees(Double(n)*10))
                }.rotationEffect(.degrees(model.angle))
                Image(systemName:model.last.icon).font(.title).foregroundStyle(.black.opacity(0.65))
            }.overlay(Circle().stroke(Color.accentColor,lineWidth:3).opacity(model.depressed ? 1 : 0))
                .offset(y:model.depressed ? 5 : 0)
                .animation(.easeOut(duration:0.08),value:model.depressed)
        }.frame(width:108,height:108).padding(6).accessibilityLabel("Surface Dial")
    }
}

struct VolumeSettings: View {
    @ObservedObject var haptics: Haptics
    @ObservedObject var model: Controller
    var curve: VolumeCurve { model.curve }
    var position: Double { model.previewPosition }
    var step: VolumeStep { model.stepMode }
    var supported: Bool { model.systemLevel != nil }
    var body: some View {
        Section {
            LabeledContent(tr("Snap volume to")) {
                Picker(tr("Snap volume to"),selection:$model.stepMode) {
                    ForEach(VolumeStep.allCases,id:\.self) { Text($0 == .curve ? tr("Off") : tr($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented)
                    .labelsHidden()
                    .segmentHints([
                        tr("Follow the volume curve without snapping to marks."),
                        tr("Snap volume to half-segment steps."),
                        tr("Snap volume to whole segments.")
                    ])
            }
            if supported && SystemVolumeIndicator.available {
                Button(tr("Test macOS volume indicator")) {
                    if let level = OutputVolume.access() { SystemVolumeIndicator.show(level) }
                }.buttonHint(tr("Show the current volume without changing it"))
            }
            LabeledContent(tr("Volume curve")) {
                Picker(tr("Volume curve"),selection:$model.curve) {
                    ForEach(VolumeCurve.allCases,id:\.self) { Text(tr($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented)
                    .labelsHidden()
                    .segmentHints([
                        tr("Make smaller adjustments at low volume and larger ones at high volume."),
                        tr("Change volume by equal amounts for equal turns at the same speed.")
                    ])
            }
            HStack(spacing:16) {
                Canvas { context,size in
                    for mode in VolumeCurve.allCases {
                        var path = Path()
                        for i in 0...48 {
                            let x = Double(i)/48
                            let point = curvePoint(mode,position:x,size:size)
                            if i == 0 { path.move(to:point) } else { path.addLine(to:point) }
                        }
                        context.stroke(path,with:.color(mode == curve ? .accentColor : .secondary.opacity(0.35)),lineWidth:2)
                    }
                    let x = position/48
                    var point = curvePoint(curve,position:x,size:size)
                    point.y = size.height - 7 - model.previewLevel * (size.height - 14)
                    let dot = Path(ellipseIn:CGRect(x:point.x-5,y:point.y-5,width:10,height:10))
                    context.fill(dot,with:.color(.accentColor))
                    context.stroke(dot,with:.color(.white),lineWidth:1.5)
                }.frame(width:116,height:64).padding(5)
                VStack(spacing:10) {
                    HStack {
                        Text(model.live ? tr("Mac volume") : tr("Preview"))
                        Spacer()
                        Text(model.previewLevel,format:.percent.precision(.fractionLength(1))).monospacedDigit()
                    }
                    HStack {
                        HStack(spacing:2) {
                            ForEach(0..<16,id:\.self) { i in
                                Rectangle().fill(.primary.opacity(0.16)).overlay(alignment:.leading) {
                                    Rectangle().fill(Color.accentColor)
                                        .scaleEffect(x:min(1,max(0,model.previewLevel*16-Double(i))),y:1,anchor:.leading)
                                }
                            }
                        }.frame(height:7).clipShape(Capsule())
                        VolumeScaleLabel(level:model.previewLevel)
                    }
                }
            }
            HStack {
                LabeledContent(tr("Sensitivity")) {
                    Slider(value:$model.tuning.sensitivity,in:0.25...2,step:0.25) { Text(tr("Sensitivity")) }
                        .labelsHidden()
                        .buttonHint(tr("Increase sensitivity to change the volume more with the same turn."))
                }
                Text(String(format:"%.2f×",model.tuning.sensitivity)).monospacedDigit().frame(width:58,alignment:.trailing)
            }
            HStack {
                LabeledContent(tr("Acceleration")) {
                    Slider(value:$model.tuning.acceleration,in:0...1,step:0.1) { Text(tr("Acceleration")) }
                        .labelsHidden()
                        .buttonHint(tr("Boost volume changes when you turn quickly. Off keeps the response independent of speed."))
                }
                Text(model.tuning.acceleration == 0 ? tr("Off") : String(format:"+%.0f%%",model.tuning.acceleration*100)).monospacedDigit().frame(width:58,alignment:.trailing)
            }
            if step != .curve {
                LabeledContent(tr("Volume feedback")) {
                    Picker(tr("Volume feedback"),selection:$haptics.everyMark) {
                        Text(tr("Per change")).tag(false)
                        Text(step == .half ? tr("Every ½ segment") : tr("Every segment")).tag(true)
                    }.pickerStyle(.segmented)
                        .labelsHidden()
                        .segmentHints([
                            tr("Play one pattern per volume update, even across several marks."),
                            step == .half ? tr("Play a pattern for each half segment crossed.") : tr("Play a pattern for each whole segment crossed.")
                        ])
                }
            }
            HStack {
                LabeledContent(tr("Test Dial silently")) {
                    Toggle(tr("Test Dial silently"),isOn:$model.testing).toggleStyle(.switch).controlSize(.small).disabled(!model.enabled)
                        .labelsHidden().fixedSize().buttonHint(tr("Try volume adjustments in the preview without changing Mac volume."))
                }
            }
            if !supported { Text(tr("System volume keys only. Custom steps are unavailable on this output.")).foregroundStyle(.secondary) }
            if !SystemVolumeIndicator.available { Text(tr("The macOS volume indicator is unavailable on this system.")).foregroundStyle(.secondary) }
        } header: {
            let hint = step == .curve ? tr("Step size follows the curve, sensitivity and acceleration.") : tr("Small turns accumulate. Haptic feedback follows changes on the volume scale.")
            HStack {
                SectionTitle(tr("Volume · All profiles"),hint + (step != .curve && haptics.everyMark ? tr(" Each crossed mark plays the profile’s pulse pattern, overriding its rotation interval.") : ""))
                Spacer()
                ResetCommand(tr("Reset volume tuning")) { model.tuning = RotationSettings() }.disabled(model.tuning == RotationSettings())
            }
        }
          .onReceive(NotificationCenter.default.publisher(for:NSWindow.didResignKeyNotification)) { note in
              if (note.object as? NSWindow) === model.window { model.testing = false }
          }
          .onAppear { model.volumeObserver.refresh() }
          .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in model.volumeObserver.refresh() }
    }
}

struct HapticSettings: View {
    @ObservedObject var haptics: Haptics
    var body: some View {
        Section {
            HStack {
                LabeledContent(tr("Haptic feedback")) {
                    Toggle(tr("Haptic feedback"),isOn:$haptics.mode.enabled).toggleStyle(.switch).controlSize(.small)
                        .labelsHidden().fixedSize().buttonHint(tr("Turn vibration on or off for all profiles."))
                }
                Text(tr(haptics.testMessage ?? haptics.status)).foregroundStyle(.secondary)
                Button(tr("Test")) { haptics.test(haptics.mode.pulses) }
                    .buttonHint(tr("Send a test pulse to the Dial"))
                    .disabled(!haptics.canTest(haptics.mode.pulses))
                    .onDisappear { haptics.cancelTest() }
            }
            if haptics.mode.enabled {
                LabeledContent(tr("Default interval")) {
                    Picker(tr("Default interval"),selection:$haptics.mode.spacing) {
                        Text(tr("Every step")).tag(1)
                        ForEach([2,3,4,6],id:\.self) { Text(tr("Every %d steps",$0)).tag($0) }
                    }
                        .labelsHidden()
                        .buttonHint(tr("Choose how many rotation steps trigger each vibration pattern."))
                }
                LabeledContent(tr("Default pulses")) {
                    Picker(tr("Default pulses"),selection:$haptics.mode.pulses) {
                        Text(tr("Single")).tag(1)
                        Text(tr("Double")).tag(2)
                        Text(tr("Triple")).tag(3)
                    }.pickerStyle(.segmented)
                        .labelsHidden()
                        .segmentHints([
                            tr("Use one pulse by default."),
                            tr("Use two pulses in succession by default."),
                            tr("Use three pulses in succession by default.")
                        ])
                }
            }
        } header: {
            SectionTitle(tr("Haptics · All profiles"),tr("Pulse count changes the vibration pattern. Motor strength and rotation sensitivity stay the same."))
        }
    }
}

private struct StandardFeedback: View {
    @ObservedObject var haptics: Haptics
    var body: some View {
        FeedbackEditor(rules:$haptics.standardRules,haptics:haptics)
    }
}

private struct FeedbackEditor: View {
    @Binding var rules: [String:FeedbackRule]
    @ObservedObject var haptics: Haptics
    var shortcut: RecordedShortcut? = nil
    @AppStorage("feedbackEditorKey") private var storedKey = Action.louder.rawValue
    private var key: String {
        if let shortcut { return shortcut.action.rawValue }
        return FeedbackEvent.standardKeys.contains(storedKey) ? storedKey : Action.louder.rawValue
    }
    private var rule: FeedbackRule { rules[key] ?? FeedbackRule.fallback(key,base:haptics.mode) }
    private var custom: Bool { rules[key] != nil }
    private var hint: String {
        if !haptics.mode.enabled { return tr("Haptic feedback is off for all profiles. Your settings are saved.") }
        if shortcut != nil { return tr("Applies only to this shortcut in this profile. Custom feedback replaces menu confirmation.") }
        return tr("• marks custom settings. Volume limits replace regular clicks. Custom actions override menu confirmation.")
    }
    private func save(_ value: FeedbackRule?) { rules[key] = value }
    private func field(_ path: WritableKeyPath<FeedbackRule,Int>) -> Binding<Int> {
        Binding(get:{rule[keyPath:path]},set:{ value in
            var edited = rule
            edited[keyPath:path] = value
            save(edited)
        })
    }
    var body: some View {
        Section {
            if shortcut == nil {
                LabeledContent(tr("Action or event")) {
                    Picker(tr("Action or event"),selection:Binding(get:{key},set:{storedKey = $0})) {
                        ForEach(FeedbackEvent.actions,id:\.self) { action in
                            Text((action == .menu ? tr("Show radial menu") : tr(action.rawValue)) + (rules[action.rawValue] == nil ? "" : " •")).tag(action.rawValue)
                        }
                        Divider()
                        ForEach(FeedbackEvent.special,id:\.self) { event in
                            Text(tr(event) + (rules[event] == nil ? "" : " •")).tag(event)
                        }
                    }
                    .labelsHidden()
                    .buttonHint(tr("Choose what to customize. A dot marks a custom feedback rule."))
                }
            }
            LabeledContent(tr("Feedback")) {
                Picker(tr("Feedback"),selection:field(\.pulses)) {
                    Text(tr("Off")).tag(0)
                    Text(tr("Single")).tag(1)
                    Text(tr("Double")).tag(2)
                    Text(tr("Triple")).tag(3)
                }.pickerStyle(.segmented)
                    .labelsHidden()
                    .segmentHints([
                        tr("Disable vibration for this action."),
                        tr("Vibrate once for this action."),
                        tr("Vibrate twice for this action."),
                        tr("Vibrate three times for this action.")
                    ])
            }
            if !FeedbackEvent.special.contains(key) && rule.pulses > 0 {
                let volume = key == Action.louder.rawValue || key == Action.quieter.rawValue
                LabeledContent(volume ? tr("Volume changes") : tr("When rotating")) {
                    Picker(volume ? tr("Volume changes") : tr("When rotating"),selection:field(\.spacing)) {
                        Text(volume ? tr("Every change") : tr("Every step")).tag(1)
                        ForEach([2,3,4,6],id:\.self) { Text(volume ? tr("Every %d changes",$0) : tr("Every %d steps",$0)).tag($0) }
                    }
                        .labelsHidden()
                        .buttonHint(tr("Choose how often this action triggers feedback as you turn the Dial."))
                }
            }
            HStack {
                Button(tr("Test feedback")) { haptics.test(rule.pulses) }
                    .buttonHint(tr("Try the feedback for this action"))
                    .disabled(!haptics.canTest(rule.pulses))
                    .onChange(of:key) { _,_ in haptics.cancelTest() }
                    .onChange(of:rule) { _,_ in haptics.cancelTest() }
                    .onDisappear { haptics.cancelTest() }
                Spacer()
                Text(custom ? tr("Custom") : tr("Default")).foregroundStyle(.secondary)
            }
            if !haptics.mode.enabled {
                Text(tr("Haptic feedback is off for all profiles. Your settings are saved.")).foregroundStyle(.secondary)
            } else if rule.pulses > 0, let message = haptics.testMessage {
                Text(tr(message)).foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                SectionTitle(shortcut?.label ?? tr("Action feedback · All profiles"),hint)
                Spacer()
                ResetCommand(tr("Reset feedback for the selected action or event")) { save(nil) }.disabled(!custom)
            }
        }
    }
}

struct WheelSettings: View {
    private final class Exchange: ObservableObject {
        @Published var slots: (source:Int, target:Int)?
        var revision = 0
    }
    @StateObject private var exchange = Exchange()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: Controller
    @Binding var profile: Profile
    let defaultItems: [Action]
    var body: some View {
        Section {
            VStack(spacing:10) {
                HStack {
                    LabeledContent(tr("Menu size")) {
                        Slider(value:Binding(get:{profile.wheelScale},set:{profile.menuScale = $0}),
                               in:0.75...2,step:0.05) { Text(tr("Menu size")) }
                            .accessibilityValue(Text(profile.wheelScale,format:.percent))
                            .labelsHidden()
                            .buttonHint(tr("Resize the radial menu and its icons for this profile."))
                    }
                    Text(profile.wheelScale,format:.percent).monospacedDigit().frame(width:52,alignment:.trailing)
                    ResetCommand(tr("Reset menu size to 100%")) { profile.menuScale = nil }
                        .disabled(profile.wheelScale == 1)
                }
                let selected = model.previewActions[profile.id] ?? profile.items.first ?? Action.none
                let sample = WheelSelection.sample(profile,selected:selected == .none ? nil : selected)
                WheelFace(editor:WheelItemEditor(insert:{ action, gap in
                    guard let items = sample.inserting(action,gap:gap) else { return }
                    profile.items = items
                    model.previewActions[profile.id] = action
                },change:changeItem,appearance:{ action in
                    model.previewActions[profile.id] = action
                    DispatchQueue.main.async { editAppearance(action,in:$profile,haptics:model.input.haptics) }
                }),wheel:sample,slots:exchange.slots,reorder:swap) { index in
                    model.previewActions[profile.id] = sample.item(at:index) ?? Action.none
                }
                .frame(maxWidth:.infinity)
                .onReceive(model.wheel.$selection) { current in
                    guard let current, current.profile.id == profile.id else { return }
                    model.previewActions[profile.id] = current.action ?? Action.none
                }
                HStack {
                    Text("\(Int((162 * profile.wheelScale).rounded())) pt").foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    Button(tr("Preview menu")) { model.showWheel(profile,preview:true) }
                        .buttonHint(tr("Preview the radial menu without running actions"))
                        .disabled(!model.enabled)
                }
            }.padding(.vertical,4)
            if profile.map[.hold] == .menu {
                let config = profile.menuHold ?? HoldSettings()
                LabeledContent(tr("Open menu")) {
                    Picker(tr("Open menu"),selection:Binding(get:{config.onRelease},set:{ value in
                        var updated = config
                        updated.onRelease = value
                        profile.menuHold = updated
                    })) {
                        Text(tr("While holding")).tag(false)
                        Text(tr("On release")).tag(true)
                    }.pickerStyle(.segmented)
                        .labelsHidden()
                        .segmentHints([
                            tr("Open the menu as soon as the hold time is reached."),
                            tr("Wait until you release the Dial after a long press to open the menu.")
                        ])
                }
                HStack {
                    LabeledContent(tr("Hold duration")) {
                        Slider(value:Binding(get:{config.duration},set:{ value in
                            var updated = config
                            updated.duration = (value*100).rounded()/100
                            profile.menuHold = updated
                        }),in:0.25...2,step:0.05) { Text(tr("Hold duration")) }
                            .labelsHidden()
                            .buttonHint(tr("Set how long you must press the Dial to open the radial menu."))
                    }
                    Text(String(format:"%.2f s",config.duration)).monospacedDigit().frame(width:58,alignment:.trailing)
                }
            }
            DisclosureRow(title:tr("Edit items") + " (\(profile.items.count))",
                          hint:tr("Show or hide the list of menu actions")) {
                VStack(spacing:8) {
                    ForEach(profile.items,id:\.self) { action in
                        HStack {
                            Label(profile.menuTitle(action),systemImage:profile.symbol(action))
                                .lineLimit(1).help(profile.title(action))
                            Spacer()
                            IconCommand(symbol:"pencil",title:tr("Edit name and icon")) { editAppearance(action,in:$profile,haptics:model.input.haptics) }
                            IconCommand(symbol:"chevron.up",title:tr("Move earlier")) { move(action,-1) }
                                .disabled(profile.items.first == action)
                            IconCommand(symbol:"chevron.down",title:tr("Move later")) { move(action,1) }
                                .disabled(profile.items.last == action)
                            IconCommand(symbol:"minus.circle",title:tr("Remove item"),role:.destructive) { changeItem(action,nil) }
                                .disabled(profile.items.count == 1)
                        }.buttonStyle(.borderless)
                    }
                    Menu(tr("Add action")) {
                        ForEach(profile.unusedMenuActions,id:\.self) { action in
                            Button {
                                let wheel = WheelSelection(profile:profile,preview:true)
                                guard let items = wheel.inserting(action,gap:profile.items.count / 2) else { return }
                                profile.items = items
                                model.previewActions[profile.id] = action
                            } label: { Label(profile.menuTitle(action),systemImage:profile.symbol(action)) }
                        }
                    }.disabled(profile.items.count >= 14)
                        .buttonHint(tr("Add an action to the radial menu"))
                }
                .animation(reduceMotion ? nil : .wheelEdit, value:profile.items)
            } accessory: {
                ResetCommand(tr("Reset menu items")) {
                    profile.items = defaultItems
                    model.previewActions[profile.id] = defaultItems.first
                }.disabled(profile.items == defaultItems)
            }
        } header: {
            let triggers = Gesture.allCases.filter { profile.map[$0] == .menu }.map(\.title)
            let usage = triggers.isEmpty ? tr("Assign Show radial menu in Gestures. Preview runs no actions.") : triggers.joined(separator:", ") + tr(" to open. Turn to select, press to confirm, hold to cancel. Preview runs no actions.")
            SectionTitle(tr("Radial menu · ") + profile.displayName,tr("Click + between icons to add. Drag to swap. Right-click an icon to edit.\n") + usage)
        }
    }
    private func changeItem(_ action:Action, _ replacement:Action?) {
        guard let index = profile.items.firstIndex(of:action) else { return }
        var updated = profile
        guard updated.editMenuItem(action,replacingWith:replacement) else { return }
        profile = updated
        model.previewActions[updated.id] = updated.items[min(index,updated.items.count-1)]
    }
    func move(_ action:Action,_ delta:Int) {
        guard let i = profile.items.firstIndex(of:action),profile.items.indices.contains(i+delta) else { return }
        // The list omits the fixed close button in the middle of the ring.
        let close = WheelSelection(profile:profile,preview:true).closeIndex
        func slot(_ index:Int) -> Int { index < close ? index : index + 1 }
        swap(slot(i),slot(i+delta))
    }
    private func swap(_ from:Int, _ to:Int) {
        let wheel = WheelSelection(profile:profile,preview:true)
        guard let moved = wheel.item(at:from), let items = wheel.reordered(from:from,to:to) else { return }
        exchange.revision += 1
        let revision = exchange.revision
        withAnimation(reduceMotion ? nil : .wheelEdit) {
            exchange.slots = (from,to)
            profile.items = items
            model.previewActions[profile.id] = moved
        } completion: {
            if exchange.revision == revision { exchange.slots = nil }
        }
    }
}

struct VolumeScaleLabel: View {
    let level: Double
    var body: some View {
        ZStack(alignment:.trailing) {
            Text("16.0 / 16").hidden().accessibilityHidden(true)
            Text(String(format:"%.1f / 16",level*16))
        }
        .monospacedDigit()
        .fixedSize()
    }
}

struct ShortcutLibrary: View {
    let haptics: Haptics
    @Binding var profile: Profile
    var body: some View {
        Section {
            ForEach(profile.shortcuts ?? []) { shortcut in
                HStack(spacing:6) {
                    Image(systemName:profile.symbol(shortcut.action))
                        .resizable().scaledToFit()
                        .frame(width:36,height:31)
                        .padding(.trailing,6).accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:2) {
                        Text(shortcut.displayName).lineLimit(1)
                        if shortcut.displayName != shortcut.label {
                            Text(shortcut.label).font(.caption).foregroundStyle(.secondary)
                        }
                    }.help(shortcut.label)
                    Spacer()
                    IconCommand(symbol:"pencil",title:tr("Edit shortcut")) {
                        DispatchQueue.main.async { editAppearance(shortcut.action,in:$profile,haptics:haptics) }
                    }
                    IconCommand(symbol:"arrow.triangle.2.circlepath",title:tr("Record shortcut again")) { record(shortcut) }
                    let last = profile.items == [shortcut.action]
                    IconCommand(symbol:"trash",title:last ? tr("Add another menu item before deleting this shortcut") : tr("Delete shortcut"),role:.destructive) {
                        remove(shortcut)
                    }.disabled(last)
                }
            }
            if (profile.shortcuts ?? []).isEmpty {
                Text(tr("No shortcuts recorded")).foregroundStyle(.secondary)
            }
            if !CGPreflightPostEventAccess() {
                Link(tr("Allow Dial in Accessibility to send shortcuts"),destination:URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        } header: {
            HStack {
                SectionTitle(tr("Keyboard shortcuts · ") + profile.displayName,tr("Assign a shortcut to a gesture or add it to the radial menu. Use the pencil to edit its name, icon and feedback. Use the circular arrows to record new keys."))
                Spacer()
                IconCommand(symbol:"plus",title:tr("Record a new keyboard shortcut")) { record(nil) }
            }.frame(maxWidth:.infinity)
        }
    }

    private func record(_ existing:RecordedShortcut?) {
        let alert = NSAlert()
        alert.messageText = tr("Record shortcut · ") + profile.displayName
        alert.informativeText = tr("Press a key with ⌘, ⌥, ⌃ or ⇧. Arrow keys and function keys also work on their own. Press Esc to cancel.")
        let display = NSTextField(labelWithString:tr("Waiting for keys…"))
        display.frame = NSRect(x:0,y:0,width:300,height:40)
        display.alignment = .center
        display.font = .systemFont(ofSize:20,weight:.medium)
        alert.accessoryView = display
        let save = alert.addButton(withTitle:tr("Save"))
        save.isEnabled = false
        alert.addButton(withTitle:tr("Cancel"))
        var captured:RecordedShortcut?
        let library = profile.shortcuts ?? []
        let monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { event in
            guard NSApp.modalWindow === alert.window, alert.window.isKeyWindow else { return event }
            if event.keyCode == 53 { NSApp.abortModal(); return nil }
            if event.isARepeat { return nil }
            captured = nil
            save.isEnabled = false
            guard var combo = RecordedShortcut(event:event) else {
                display.stringValue = tr("Add a modifier key")
                return nil
            }
            if let existing { combo.inheritAppearance(from:existing) }
            guard !library.contains(where:{ $0.id != combo.id && $0.code == combo.code && $0.modifiers == combo.modifiers }) else {
                display.stringValue = tr("%@ is already saved",combo.label)
                return nil
            }
            display.stringValue = combo.label
            captured = combo
            save.isEnabled = true
            return nil
        }
        defer { if let monitor { NSEvent.removeMonitor(monitor) } }
        guard alert.runModal() == .alertFirstButtonReturn, let captured else { return }
        var updated = library
        if let index = updated.firstIndex(where:{ $0.id == captured.id }) { updated[index] = captured }
        else { updated.append(captured) }
        profile.shortcuts = updated
        if existing == nil {
            DispatchQueue.main.async { editAppearance(captured.action,in:$profile,haptics:haptics) }
        }
    }

    private func remove(_ shortcut:RecordedShortcut) {
        let alert = NSAlert()
        alert.messageText = tr("Delete %@ from %@?",shortcut.label,profile.displayName)
        alert.informativeText = tr("This removes the shortcut from the radial menu and sets its gestures to Do nothing.")
        alert.addButton(withTitle:tr("Cancel"))
        alert.addButton(withTitle:tr("Delete"))
        if alert.runModal() == .alertSecondButtonReturn { profile.removeShortcut(shortcut.action) }
    }
}

private func editAppearance(_ action:Action, in profile:Binding<Profile>, haptics:Haptics) {
    let draft = AppearanceDraft(action,profile:profile.wrappedValue)
    let panel = NSPanel(contentRect:.zero,styleMask:[.titled],backing:.buffered,defer:false)
    let shortcut = profile.wrappedValue.shortcut(action)
    panel.title = (shortcut == nil ? tr("Name & icon · ") : tr("Keyboard shortcuts · ")) + profile.wrappedValue.displayName + " · " + draft.originalTitle
    let content = VStack(spacing:12) {
        if let shortcut {
            ShortcutEditor(draft:draft,profile:profile.wrappedValue,shortcut:shortcut,haptics:haptics)
        } else {
            AppearanceEditor(draft:draft,profile:profile.wrappedValue)
        }
        Divider()
        HStack {
            Spacer()
            Button(tr("Cancel")) { NSApp.stopModal(withCode:.cancel) }.keyboardShortcut(.cancelAction).buttonHint(tr("Discard changes"))
            Button(tr("Save")) { NSApp.stopModal(withCode:.OK) }.keyboardShortcut(.defaultAction).buttonHint(shortcut == nil ? tr("Save the name and icon") : tr("Save shortcut settings"))
        }
    }.padding(16).frame(width:480)
    let view = DialHostingView(rootView:content)
    panel.contentView = view
    panel.setContentSize(view.fittingSize)
    panel.center()
    defer { panel.orderOut(nil) }
    guard NSApp.runModal(for:panel) == .OK else { return }
    var updated = profile.wrappedValue
    draft.apply(to:&updated)
    profile.wrappedValue = updated
}

private struct ShortcutEditor: View {
    @ObservedObject var draft: AppearanceDraft
    let profile: Profile
    let shortcut: RecordedShortcut
    let haptics: Haptics

    var body: some View {
        VStack(spacing:12) {
            Picker(tr("Edit shortcut"),selection:$draft.showingFeedback) {
                Text(tr("Name & icon")).tag(false)
                Text(tr("Action feedback")).tag(true)
            }.pickerStyle(.segmented).labelsHidden()
                .segmentHints([tr("Edit name and icon"),tr("Set vibrations for individual actions and events.")])
            if draft.showingFeedback {
                Form {
                    FeedbackEditor(rules:$draft.rules,haptics:haptics,shortcut:shortcut)
                }.formStyle(.grouped).scrollContentBackground(.hidden)
                    .frame(width:440,height:428)
            } else {
                AppearanceEditor(draft:draft,profile:profile)
            }
        }
    }
}

struct AppearanceEditor: View {
    @ObservedObject var draft: AppearanceDraft
    let profile: Profile
    private var sample: WheelSelection {
        var p = profile
        draft.apply(to:&p)
        if !p.items.contains(draft.action) { p.items = [draft.action] + p.items.prefix(13) }
        p.menuScale = 0.85
        return WheelSelection.sample(p,selected:draft.action)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:16) {
                WheelFace(wheel:sample) { _ in }.allowsHitTesting(false)
                VStack(alignment:.leading,spacing:8) {
                    Text(tr("Display name")).font(.headline)
                    TextField(draft.originalTitle,text:$draft.name).textFieldStyle(.roundedBorder)
                    Text(draft.symbol ?? draft.originalSymbol).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    HStack {
                        Button(tr("Default icon")) { draft.symbol = nil }.buttonHint(tr("Restore the default icon")).disabled(draft.symbol == nil)
                        ResetCommand(tr("Reset name and icon")) { draft.reset() }.disabled(draft.name.isEmpty && draft.symbol == nil)
                    }
                }
            }
            TextField(tr("Search or enter an exact SF Symbol name"),text:$draft.query)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                let names = draft.matches
                if names.isEmpty { Text(tr("No matching symbol on this Mac")).foregroundStyle(.secondary).padding() }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:38),spacing:5)],spacing:5) {
                    ForEach(names,id:\.self) { name in
                        Button { draft.symbol = name } label: {
                            Image(systemName:name).font(.system(size:17))
                                .frame(width:37,height:35).contentShape(Rectangle())
                                .foregroundStyle((draft.symbol ?? draft.originalSymbol) == name ? Color.white : Color.primary)
                                .background((draft.symbol ?? draft.originalSymbol) == name ? Color.accentColor : Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:7))
                        }.buttonStyle(.plain).buttonHint(tr("Use ") + name).accessibilityLabel(name)
                    }
                }.padding(3)
            }.id(draft.query)
            Text(tr("Select a symbol above. Leave the name blank to use the original label."))
                .font(.caption).foregroundStyle(.secondary)
        }.padding(4).frame(width:440,height:428)
    }
}
