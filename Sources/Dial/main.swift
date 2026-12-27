import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

final class Controller: NSObject, NSApplicationDelegate, ObservableObject, NSMenuDelegate {
    @Published var theme = AppTheme.saved() {
        didSet {
            theme.save()
            NSApp.appearance = theme.appearance
        }
    }
    @Published var language = AppLanguage.saved() {
        didSet {
            language.save()
            refreshLanguage()
        }
    }

    @objc private func refreshLanguage() {
        let next = language.resolved()
        guard next != AppLanguage.current else { return }
        AppLanguage.current = next
        wheel.close()
        if let toolbar = window?.toolbar {
            for index in toolbar.items.indices.reversed() {
                let id = toolbar.items[index].itemIdentifier
                if id.rawValue.hasPrefix("Dial.") {
                    toolbar.removeItem(at:index)
                    toolbar.insertItem(withItemIdentifier:id,at:index)
                }
            }
        }
        objectWillChange.send()
    }

    let updates = UpdateChecker()
    let loginItem = LoginItemState()
    let input = DialInput()
    var bar: NSStatusItem!
    var window: NSWindow?
    @Published var headerHighlight: CGFloat = 0
    @Published var sidebarVisible = true
    @Published var status = "Waiting for Surface Dial"
    let wheel = RadialMenu()
    @Published var previewActions: [String:Action] = [:]
    @Published var enabled = true {
        didSet {
            guard enabled != oldValue else { return }
            input.cancelHold()
            input.haptics.cancelMarks()
            rotation = RotationTracker()
            if !enabled {
                testing = false
                wheel.close()
            }
        }
    }
    @Published var profiles = Profile.load() {
        didSet {
            if let data = try? JSONEncoder().encode(profiles) {
                UserDefaults.standard.set(data,forKey:"profiles")
            }
        }
    }
    // SwiftUI can retain an editor during deletion or while a panel closes.
    // A shifted array index must never redirect an edit to another application.
    func binding(for profile: Profile) -> Binding<Profile> {
        Binding(get: { self.profiles.first { $0.id == profile.id } ?? profile }, set: { edited in
            guard edited.id == profile.id,
                  let index = self.profiles.firstIndex(where:{ $0.id == profile.id }) else { return }
            self.profiles[index] = edited
        })
    }
    @Published var selected: String? = "*" {
        didSet {
            if let selected { previewProfileID = selected }
            if oldValue != selected { testing = false }
        }
    }
    private var previewProfileID = "*"
    var previewProfile: Profile { profiles.first { $0.id == previewProfileID } ?? profiles[0] }
    @Published var profileTab = ProfileTab.gestures
    @Published var settingsTab = SettingsTab.volume {
        didSet { if settingsTab != .volume { testing = false } }
    }
    @Published var focus = ""
    @Published var last: Gesture = .right
    @Published var angle = 0.0
    @Published var buttonDown = false
    @Published var previewDown = false
    var depressed: Bool { buttonDown || previewDown }
    private var previewGeneration = 0
    var active: Profile { profiles.first { $0.id == focus } ?? profiles[0] }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = theme.appearance
        input.haptics.loadRules(from:profiles[0])
        // Refresh moved applications once, outside the gesture and rendering paths.
        for index in profiles.indices where profiles[index].id != "*" {
            let profile = profiles[index]
            if !FileManager.default.fileExists(atPath:profile.path),
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:profile.id) {
                profiles[index].path = url.path
            }
        }
        NotificationCenter.default.addObserver(self,selector:#selector(refreshLanguage),name:NSLocale.currentLocaleDidChangeNotification,object:nil)
        bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        bar.button?.image = NSImage(systemSymbolName:"dial.medium",accessibilityDescription:"Dial") ?? NSImage(systemSymbolName:"circle",accessibilityDescription:"Dial")
        bar.menu = NSMenu()
        bar.menu?.delegate = self
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(changed),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        changed()
        input.onStatus = { [weak self] in self?.status = $0; if $0 != "Connected" { self?.wheel.close() } }
        volumeObserver.onLevel = { [weak self] in self?.syncVolume($0) }
        OutputVolume.onWrite = { [weak self] in self?.syncVolume($0) }
        volumeObserver.refresh()
        configureGestures()
        input.onButton = { [weak self] down in
            guard let self else { return }
            self.previewGeneration += 1
            self.previewDown = false
            self.buttonDown = down
        }
        input.start()
        updates.beforeRestart = { [weak self] in
            self?.wheel.close()
            self?.input.stop()
        }
        updates.resumeInput = { [weak self] in self?.input.start() }
        updates.schedule()
        let firstLaunch = !UserDefaults.standard.bool(forKey:"opened")
        if CommandLine.arguments.contains("--settings") || (firstLaunch && SMAppService.mainApp.status != .enabled) {
            settings()
            UserDefaults.standard.set(true,forKey:"opened")
        }
    }
    func configureGestures() {
        input.onEvent = { [weak self] in self?.receive($0) }
        input.allowHeldRotation = { [weak self] in self?.wheel.selection != nil }
        input.holdSettings = { [weak self] in
            guard let self, self.enabled else { return HoldSettings(onRelease:true) }
            if let wheel = self.wheel.selection {
                return HoldSettings(duration:wheel.profile.menuHold?.duration ?? 0.55,onRelease:true)
            }
            guard self.active.map[.hold] == .menu else { return HoldSettings(onRelease:true) }
            return self.active.menuHold ?? HoldSettings()
        }
    }
    @objc func changed() {
        rotation = RotationTracker()
        input.haptics.cancelMarks()
        input.cancelHold()
        wheel.close()
        focus = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    }
    func animate(_ g: Gesture) {
        updateGesture(g)
        previewGeneration += 1
        let generation = previewGeneration
        previewDown = ![.left,.right].contains(g)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) {
            if self.previewGeneration == generation { self.previewDown = false }
        }
    }
    func updateGesture(_ g: Gesture) {
        last = g
        withAnimation(.easeOut(duration:0.16)) {
            angle += [.left,.heldLeft].contains(g) ? -35 : [.right,.heldRight].contains(g) ? 35 : 0

        }

    }
    private var rotation = RotationTracker()
    @Published var stepMode = VolumeStep.current {
        didSet {
            input.haptics.cancelMarks()
            UserDefaults.standard.set(stepMode.rawValue,forKey:"volumeStep")
            rotation = RotationTracker()
        }
    }
    @Published var previewPosition = 24.0
    let volumeObserver = VolumeObserver()
    @Published private(set) var systemLevel: Double?
    var live: Bool { !testing && systemLevel != nil }
    var previewLevel: Double {
        if live, let level = systemLevel { return level }
        return stepMode.quantize(curve.level(previewPosition/48))
    }
    func syncVolume(_ level:Double?) {
        if systemLevel != level { systemLevel = level }
        guard !testing, let level else { return }
        let position = curve.position(level)*48
        if previewPosition != position { previewPosition = position }
    }
    @Published var testing = false {
        didSet {
            rotation = RotationTracker()
            if !testing && oldValue { volumeObserver.refresh() }
        }
    }
    @Published var curve = VolumeCurve.current {
        didSet {
            UserDefaults.standard.set(curve.rawValue,forKey:"volumeCurve")
            if live { syncVolume(systemLevel) }
            rotation = RotationTracker()
        }
    }
    @Published var tunings = (UserDefaults.standard.data(forKey:"tunings").flatMap {
        try? JSONDecoder().decode([String:RotationSettings].self,from:$0)
    } ?? [:])
    var tuning: RotationSettings {
        get { tunings[curve.rawValue]?.bounded ?? RotationSettings() }
        set {
            tunings[curve.rawValue] = newValue
            UserDefaults.standard.set(try? JSONEncoder().encode(tunings),forKey:"tunings")
            rotation = RotationTracker()
        }
    }
    func receive(_ g: Gesture) {
        updateGesture(g)
        guard NSApp.modalWindow == nil, enabled else { return }
        let direction: Int
        switch g {
        case .left, .heldLeft: direction = -1
        case .right, .heldRight: direction = 1
        default: direction = 0
        }
        if wheel.selection != nil {
            switch g {
            case .press: wheel.confirm()
            case .hold: wheel.close()
            default: wheel.turn(direction)
            }
            return
        }
        let p = active
        let a = p.map[g] ?? Action.none
        let silent = testing && window?.isKeyWindow == true
        let adjustsVolume = silent || a == .louder || a == .quieter
        let steps = direction == 0 || !adjustsVolume ? 0 : rotation.steps(direction,at:ProcessInfo.processInfo.systemUptime,settings:tuning)
        let perMark = direction != 0 && stepMode != .curve && input.haptics.everyMark
        if silent {
            let profile = previewProfile
            let old = previewLevel
            previewPosition = min(48,max(0,previewPosition + steps))
            if direction != 0 {
                FeedbackEvent.volume(from:old,to:previewLevel,mode:stepMode,everyMark:perMark) { special in
                    let key = direction > 0 ? Action.louder.rawValue : Action.quieter.rawValue
                    if perMark { input.haptics.playMark(profile,special ?? key) }
                    else { input.haptics.play(profile,special ?? key,rotating:special == nil) }
                }
            }
            return
        }
        if a == .menu {
            showWheel(p,preview:false)
        } else {
            let each = perMark && (a == .louder || a == .quieter)
            p.perform(a,volumeSteps:direction == 0 ? 1 : abs(steps),everyMark:each) { special in
                if each { input.haptics.playMark(p,special ?? a.rawValue); return }
                input.haptics.play(p,special ?? a.rawValue,rotating:direction != 0 && special == nil)
            }
        }
    }
    func populate(_ menu:NSMenu,_ actions:[Action]) {
        for a in actions {
            let item = menu.addItem(withTitle:tr(a.rawValue),action:#selector(execute(_:)),keyEquivalent:"")
            item.target = self
            item.representedObject = a
        }
    }
    func showWheel(_ profile:Profile,preview:Bool) {
        input.haptics.play(profile,Action.menu.rawValue)
        wheel.show(profile,preview:preview,feedback:{ [weak self] key in
            self?.input.haptics.play(profile,key)
        },perform:{ [weak self] action in
            guard let self else { return }
            let key = input.haptics.customRule(profile,action.rawValue) == nil ? FeedbackEvent.confirm : action.rawValue
            if preview {
                self.input.haptics.play(profile,key)
            } else {
                profile.perform(action) { special in self.input.haptics.play(profile,special ?? key) }
            }
        })
    }
    @objc func execute(_ item:NSMenuItem) {
        (item.representedObject as? Action)?.run()
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        guard menu === bar.menu else { return }
        menu.appearance = theme.appearance
        menu.removeAllItems()
        menu.addItem(withTitle:tr(status),action:nil,keyEquivalent:"")
        menu.addItem(withTitle:tr("Profile · ") + active.displayName,action:nil,keyEquivalent:"")
        menu.addItem(.separator())
        menu.addItem(withTitle:tr("Show Dial"),action:#selector(showDial),keyEquivalent:"").target = self
        menu.addItem(withTitle:enabled ? tr("Pause Dial") : tr("Resume Dial"),action:#selector(toggle),keyEquivalent:"").target = self
        menu.addItem(.separator())
        populate(menu,[.louder,.quieter,.mute])
        menu.addItem(.separator())
        populate(menu,[.play,.previous,.next])
        menu.addItem(.separator())
        menu.addItem(withTitle:tr("Settings…"),action:#selector(settings),keyEquivalent:",").target = self
        menu.addItem(themeMenuItem())
        menu.addItem(loginItem.menuItem())
        menu.addItem(.separator())
        if updates.installing {
            menu.addItem(withTitle:updates.message, action:nil, keyEquivalent:"")
        } else {
            if let tag = updates.available, !updates.checking {
                menu.addItem(withTitle:tr("Install Dial %@…",tag),action:#selector(openUpdate),keyEquivalent:"").target = self
            }
            menu.addItem(withTitle:tr(updates.checking ? "Checking for updates…" : "Check for Updates…"),
                         action:updates.checking ? nil : #selector(checkForUpdates),keyEquivalent:"").target = self
        }
        menu.addItem(withTitle:tr("Help"),action:#selector(showHelp),keyEquivalent:"").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:tr("Quit Dial"),action:updates.installing ? nil : #selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    }
    @objc func toggle() { enabled.toggle() }
    @objc func showHelp() {
        settingsTab = .help
        settings()
    }
    @objc func settings() {
        selected = nil
        showDial()
    }
    @objc func showDial() {
        if window == nil {
            let w = PreferencesWindow(contentRect:NSRect(x:0,y:0,width:810,height:762),
                             styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            w.model = self
            let host = DialHostingView(rootView:Preferences(model:self))
            host.sizingOptions = []
            w.contentView = host
            w.title = "Dial"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.titlebarSeparatorStyle = .none
            w.toolbarStyle = .unified
            let toolbar = NSToolbar(identifier:"DialToolbar")
            toolbar.displayMode = .iconOnly
            toolbar.delegate = self
            w.toolbar = toolbar
            // Enforce the frame minimum after AppKit has installed the unified toolbar.
            w.minSize = Preferences.minimumSize
            w.delegate = self
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width:810,height:762))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps:true)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }
    func removeProfile(_ id:String) {
        guard id != "*", let index = profiles.firstIndex(where:{$0.id == id}) else { return }
        if selected == id { selected = "*" }
        if previewProfileID == id { previewProfileID = "*" }
        if wheel.selection?.profile.id == id { wheel.close() }
        previewActions[id] = nil
        profiles.remove(at:index)
    }

    func add() { chooseApplication(copying:nil) }
    func duplicate(_ profile:Profile) { chooseApplication(copying:profile) }

    private func chooseApplication(copying source:Profile?) {
        let panel = NSOpenPanel()
        if let source {
            panel.message = tr("Choose an application without a profile to copy “%@” and its shortcuts.",source.displayName)
            panel.prompt = tr("Duplicate")
        }
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath:"/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url:url)?.bundleIdentifier else {return}
        if !profiles.contains(where:{$0.id == id}) {
            var p = source ?? profiles[0].withoutShortcuts
            p.id = id
            p.path = url.path
            profiles.append(p)
        } else if source != nil {
            let alert = NSAlert()
            alert.messageText = tr("This application already has a profile.")
            alert.informativeText = tr("Choose another application to duplicate the profile. No changes were made.")
            alert.runModal()
            return
        }
        selected = id
    }
}
let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
