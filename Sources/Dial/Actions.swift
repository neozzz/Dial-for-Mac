import Cocoa
import IOKit.hidsystem

// Keep the original single-string encoding for existing profiles.
struct Action: RawRepresentable, Hashable, Codable, CaseIterable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
    static let quieter = Action(rawValue:"Volume down")
    static let louder = Action(rawValue:"Volume up")
    static let play = Action(rawValue:"Play or pause")
    static let mute = Action(rawValue:"Mute or unmute")
    static let previous = Action(rawValue:"Previous track")
    static let next = Action(rawValue:"Next track")
    static let up = Action(rawValue:"Scroll up")
    static let down = Action(rawValue:"Scroll down")
    static let back = Action(rawValue:"Back")
    static let forward = Action(rawValue:"Forward")
    static let undo = Action(rawValue:"Undo")
    static let redo = Action(rawValue:"Redo")
    static let zoomIn = Action(rawValue:"Zoom in")
    static let zoomOut = Action(rawValue:"Zoom out")
    static let menu = Action(rawValue:"Show action menu")
    static let none = Action(rawValue:"Do nothing")
    static let allCases: [Action] = [.quieter, .louder, .play, .mute, .previous, .next, .up, .down, .back, .forward, .undo, .redo, .zoomIn, .zoomOut, .menu, .none]
    func run(volumeSteps: Double = 1, everyMark: Bool = false, feedback: (String?) -> Void = { _ in }) {
        if self == .quieter || self == .louder {
            let direction = self == .louder ? 1.0 : -1.0
            let changed = OutputVolume.access(direction * volumeSteps) { old, new in
                FeedbackEvent.volume(from:Double(old), to:Double(new), mode:VolumeStep.current, everyMark:everyMark, emit:feedback)
            }
            if let changed {
                SystemVolumeIndicator.show(changed)
                return
            }
        }
        // Media-key fallback has no confirmed volume reading.
        if self != .quieter && self != .louder { feedback(nil) }
        let media: [Action:Int32] = [.quieter:1,.louder:0,.play:16,.mute:7,.previous:18,.next:17]
        if let key = media[self] {
            for state: Int in [0xa00,0xb00] {
                NSEvent.otherEvent(with:.systemDefined, location:.zero, modifierFlags:.init(rawValue:UInt(state)), timestamp:ProcessInfo.processInfo.systemUptime, windowNumber:0, context:nil, subtype:8, data1:Int(key)<<16 | state, data2:-1)?.cgEvent?.post(tap:.cghidEventTap)
            }
        } else if self == .up || self == .down {
            CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:self == .up ? 3 : -3,wheel2:0,wheel3:0)?.post(tap:.cghidEventTap)
        } else if let code = [Action.back:33,.forward:30,.undo:6,.redo:6,.zoomIn:24,.zoomOut:27][self] {
            for down in [true,false] {
                let event = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:down)
                event?.flags = self == .redo ? [.maskCommand,.maskShift] : .maskCommand
                event?.post(tap:.cghidEventTap)
            }
        }
    }
}
struct MenuAppearance: Codable, Equatable {
    var name: String?
    var symbol: String?
}

struct Profile: Codable, Identifiable {
    var menuAppearance: [String:MenuAppearance]?
    var id = "*"
    var path = ""
    var map: [Gesture:Action] = [.left:.quieter,.right:.louder,.press:.play,.hold:.menu,.heldLeft:.previous,.heldRight:.next]
    var shortcuts: [RecordedShortcut]?
    var feedback: [String:FeedbackRule]?
    var menuHold: HoldSettings?
    var menuScale: Double?
    var wheelScale: Double { min(2,max(0.75,menuScale ?? 1)) }
    var wheelSize: CGFloat { ceil(176 * wheelScale) }
    var items: [Action] = [.play,.mute,.previous,.next]
}
extension Gesture {
    var title: String {
        switch self {
        case .left: return tr("Turn left")
        case .right: return tr("Turn right")
        case .press: return tr("Press")
        case .hold: return tr("Long press")
        case .heldLeft: return tr("Press and turn left")
        case .heldRight: return tr("Press and turn right")
        }
    }
    var icon: String {
        switch self {
        case .left,.heldLeft: return "arrow.counterclockwise"
        case .right,.heldRight: return "arrow.clockwise"
        case .press: return "hand.tap"
        case .hold: return "hand.point.down"
        }
    }
}

struct RecordedShortcut: Codable, Identifiable, Equatable {
    var id = UUID()
    var customName: String?
    var symbolName: String?
    var displayName: String {
        let name = customName?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        return name.isEmpty ? label : name
    }
    var validSymbol: String? {
        guard let symbolName, NSImage(systemSymbolName:symbolName,accessibilityDescription:nil) != nil else { return nil }
        return symbolName
    }
    mutating func inheritAppearance(from previous: RecordedShortcut) {
        id = previous.id
        customName = previous.customName
        symbolName = previous.symbolName
    }
    let code: UInt16
    let modifiers: UInt
    let key: String
    var action: Action { Action(rawValue:"shortcut:" + id.uuidString) }
    var flags: NSEvent.ModifierFlags { .init(rawValue:modifiers) }
    var label: String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        return text + key
    }
    init?(event:NSEvent) {
        guard event.type == .keyDown, !event.isARepeat, event.keyCode != 53 else { return nil }
        code = event.keyCode
        modifiers = event.modifierFlags.intersection([.command,.shift,.option,.control]).rawValue
        let names:[UInt16:String] = [36:"↩",48:"⇥",49:"Space",51:"⌫",76:"⌤",115:"↖",116:"⇞",117:"⌦",119:"↘",121:"⇟",123:"←",124:"→",125:"↓",126:"↑"]
        let functions:[UInt16] = [122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
        if let name = names[event.keyCode] { key = name }
        else if let i = functions.firstIndex(of:event.keyCode) { key = "F\(i+1)" }
        else {
            guard modifiers != 0, let text = event.charactersIgnoringModifiers, !text.isEmpty else { return nil }
            key = text.uppercased()
        }
    }
    func events() -> [CGEvent] {
        [true,false].compactMap { down in
            let event = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down)
            event?.flags = CGEventFlags(rawValue:UInt64(modifiers))
            return event
        }
    }
}

extension Profile {
    // Keep valid neighbours when an older or damaged profile cannot be decoded.
    private struct Stored: Decodable {
        let value: Profile?
        init(from decoder: Decoder) { value = try? Profile(from: decoder) }
    }

    static func load(from defaults: UserDefaults = .standard) -> [Profile] {
        guard let data = defaults.data(forKey:"profiles") else { return [Profile()] }
        let entries = try? JSONDecoder().decode([Stored].self,from:data)
        var fallback = Profile()
        var apps: [Profile] = []
        var ids = Set<String>()
        for entry in entries ?? [] {
            guard var profile = entry.value, !profile.id.isEmpty,
                  ids.insert(profile.id).inserted else { continue }
            var shortcutIDs = Set<UUID>()
            profile.shortcuts = profile.shortcuts?.filter { shortcutIDs.insert($0.id).inserted }
            profile.feedback = profile.feedback?.mapValues(\.bounded)
            let valid = Set(profile.actions)
            for gesture in Gesture.allCases {
                if let action = profile.map[gesture], !valid.contains(action) {
                    profile.map[gesture] = Action.none
                }
            }
            var used = Set<Action>()
            profile.items = Array(profile.items.filter {
                valid.contains($0) && $0 != .none && $0 != .menu && used.insert($0).inserted
            }.prefix(14))
            if profile.items.isEmpty { profile.items = Profile().items }
            if let duration = profile.menuHold?.duration {
                profile.menuHold?.duration = min(2,max(0.25,duration))
            }
            if profile.id == "*" { fallback = profile }
            else { apps.append(profile) }
        }
        if entries == nil || entries?.count != ids.count {
            defaults.set(data,forKey:"profilesBeforeRecovery")
        }
        return [fallback] + apps
    }

    var displayName: String {
        if id == "*" { return tr("Default") }
        guard !path.isEmpty else { return id }
        return URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent
    }
    var actions: [Action] { Action.allCases + (shortcuts ?? []).map(\.action) }
    func shortcut(_ action:Action) -> RecordedShortcut? { shortcuts?.first { $0.action == action } }
    func title(_ action:Action) -> String {
        if action == .menu { return tr("Show radial menu") }
        return shortcut(action)?.displayName ?? (action.rawValue.hasPrefix("shortcut:") ? tr("Missing shortcut") : tr(action.rawValue))
    }
    mutating func removeShortcut(_ action:Action) {
        shortcuts?.removeAll { $0.action == action }
        feedback?[action.rawValue] = nil
        for g in Gesture.allCases where map[g] == action { map[g] = Action.none }
        items.removeAll { $0 == action }
        if items.isEmpty { items = [.play] }
    }
    var withoutShortcuts: Profile {
        var copy = self
        for shortcut in shortcuts ?? [] { copy.removeShortcut(shortcut.action) }
        return copy
    }
    func perform(_ action:Action,volumeSteps:Double = 1,everyMark:Bool = false,feedback:(String?) -> Void) {
        if let shortcut = shortcut(action) {
            guard CGPreflightPostEventAccess() else { return }
            let events = shortcut.events()
            guard events.count == 2 else { return }
            for event in events { event.post(tap:.cghidEventTap) }
            feedback(nil)
        } else {
            action.run(volumeSteps:volumeSteps,everyMark:everyMark,feedback:feedback)
        }
    }
}
