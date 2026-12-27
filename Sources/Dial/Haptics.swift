import Foundation
import IOKit.hid

struct HapticMode: Codable, Equatable {
    var enabled = true
    var spacing = 1
    var pulses = 1

    var bounded: Self {
        Self(enabled:enabled,spacing:FeedbackRule.validSpacing(spacing),pulses:min(3,max(1,pulses)))
    }

    func report(original: [UInt8]) -> [UInt8] {
        var bytes = original
        // Suppress automatic clicks. The foreground profile decides which pulses to send.
        bytes[3] = 0
        bytes[4] = 2
        return bytes
    }
    var pulseReport: [UInt8] { [1,UInt8(bounded.pulses-1),3,80,0] }
}

enum DialReports {
    static func read(_ device: IOHIDDevice) -> [UInt8]? {
        var bytes: [UInt8] = [1,0,0,0,0,0,0,0]
        var n = bytes.count
        guard IOHIDDeviceGetReport(device,kIOHIDReportTypeFeature,1,&bytes,&n) == 0,
              n == 8, bytes[0] == 1 else { return nil }
        return bytes
    }
    static func write(_ device: IOHIDDevice, _ bytes: [UInt8]) -> Bool {
        IOHIDDeviceSetReport(device,kIOHIDReportTypeFeature,1,bytes,bytes.count) == 0
    }
    static func pulse(_ device: IOHIDDevice, _ mode: HapticMode) -> Bool {
        IOHIDDeviceSetReport(device,kIOHIDReportTypeOutput,1,mode.pulseReport,5) == 0
    }
}

final class Haptics: ObservableObject {
    @Published var standardRules: [String:FeedbackRule] = [:] {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(standardRules),forKey:"standardFeedback")
            cadence = FeedbackCadence()
            cancelMarks()
        }
    }
    func loadRules(from defaultProfile:Profile) {
        let saved = UserDefaults.standard.data(forKey:"standardFeedback").flatMap {
            try? JSONDecoder().decode([String:FeedbackRule].self,from:$0)
        }
        standardRules = (saved ?? defaultProfile.feedback ?? [:])
            .filter { FeedbackEvent.standardKeys.contains($0.key) }.mapValues(\.bounded)
    }
    func customRule(_ profile:Profile, _ key:String) -> FeedbackRule? {
        FeedbackEvent.standardKeys.contains(key) ? standardRules[key] : profile.feedback?[key]
    }
    func resolvedRule(_ profile:Profile, _ key:String) -> FeedbackRule {
        customRule(profile,key) ?? FeedbackRule.fallback(key,base:mode)
    }
    @Published var status = "Waiting for Dial"
    @Published var mode = UserDefaults.standard.data(forKey:"haptics").flatMap {
        try? JSONDecoder().decode(HapticMode.self,from:$0).bounded
    } ?? HapticMode() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(mode),forKey:"haptics")
            cancelTest()
            apply()
        }
    }
    @Published var everyMark = UserDefaults.standard.bool(forKey:"volumeEveryMark") {
        didSet {
            UserDefaults.standard.set(everyMark,forKey:"volumeEveryMark")
            cancelMarks()
        }
    }
    private var marks = MarkBuffer()
    private var markTimer: Timer?
    func cancelMarks() {
        marks = MarkBuffer()
        nextPulse = nil
        markTimer?.invalidate()
        markTimer = nil
    }
    func playMark(_ profile:Profile, _ key:String) {
        guard ready, mode.enabled else { return }
        let rule = resolvedRule(profile,key)
        marks.append(rule.pulses)
        deliverMark()
    }
    private func deliverMark() {
        guard ready, mode.enabled, !pending, markTimer == nil, let number = marks.take() else { return }
        pulse(number)
        // Keep individual HID commands distinct, including the 80 ms device repeats.
        let delay = 0.035 + Double(number-1)*0.08
        let timer = Timer(timeInterval:delay,repeats:false) { [weak self] _ in
            self?.markTimer = nil
            self?.deliverMark()
        }
        markTimer = timer
        RunLoop.main.add(timer,forMode:.common)
    }
    private let queue = DispatchQueue(label:"Dial.haptics")
    private var device: IOHIDDevice?
    private var generation = 0
    private var cadence = FeedbackCadence()
    private var ready = false
    private var pending = false
    @Published private(set) var testMessage: String?
    private var waitingTest: Int?
    private var testTimer: Timer?
    private var testID = 0

    func canTest(_ pulses:Int) -> Bool {
        mode.enabled && (1...3).contains(pulses)
    }

    func cancelTest() {
        testID += 1
        testTimer?.invalidate()
        testTimer = nil
        waitingTest = nil
        if testMessage != nil { testMessage = nil }
    }

    func test(_ pulses:Int) {
        cancelTest()
        guard canTest(pulses) else { return }
        guard let device else {
            waitingTest = pulses
            testMessage = "Wake Dial within 10 seconds to test."
            let timer = Timer(timeInterval:10,repeats:false) { [weak self] _ in
                self?.cancelTest()
            }
            testTimer = timer
            RunLoop.main.add(timer,forMode:.common)
            return
        }
        // A feature report read can fail even when the output report works.
        // Serialize the test behind configuration without enabling normal feedback.
        testMessage = "Testing…"
        queue.async { [weak self, testID] in
            let sent = DialReports.pulse(device,HapticMode(pulses:pulses))
            RunLoop.main.perform(inModes:[.common]) { [weak self] in
                guard let self, self.testID == testID else { return }
                self.testMessage = sent ? "Test sent" : "Pulse failed"
            }
        }
    }

    func connect(_ device: IOHIDDevice?) {
        let requested = waitingTest
        cancelTest()
        self.device = device
        apply()
        if device != nil, let requested { test(requested) }
    }
    private func apply() {
        cancelMarks()
        generation += 1
        ready = false
        cadence = FeedbackCadence()
        guard let device else { status = "Waiting for Dial"; return }
        status = "Applying…"
        queue.async { [weak self, mode, generation] in
            var verified = false
            if let original = DialReports.read(device) {
                let report = mode.report(original:original)
                verified = (original == report || DialReports.write(device,report)) && DialReports.read(device) == report
            }
            RunLoop.main.perform(inModes:[.common]) { [weak self, verified] in
                guard let self, self.generation == generation else { return }
                self.ready = verified
                self.status = verified ? (mode.enabled ? "Active" : "Off") : "Could not verify settings"
            }
        }
    }
    func play(_ profile: Profile, _ key: String, rotating: Bool = false) {
        guard ready, mode.enabled else { return }
        let rule = resolvedRule(profile,key)
        if cadence.shouldPlay(profile.id,key,rule,rotating:rotating) {
            pulse(rule.pulses, priority: !rotating)
        }
    }
    private var nextPulse: Int?
    func pulse(_ pulses: Int? = nil, priority: Bool = true) {
        guard let device, mode.enabled, ready else { return }
        let number = pulses ?? mode.pulses
        guard number > 0 else { return }
        if pending {
            if priority { nextPulse = number }
            return
        }
        pending = true
        queue.async { [weak self, generation] in
            let sent = DialReports.pulse(device,HapticMode(pulses:number))
            RunLoop.main.perform(inModes:[.common]) { [weak self] in
                guard let self else { return }
                self.pending = false
                guard self.generation == generation else { self.nextPulse = nil; return }
                self.status = sent ? "Active" : "Pulse failed"
                if let next = self.nextPulse { self.nextPulse = nil; self.pulse(next) }
                self.deliverMark()
            }
        }
    }
}

struct MarkBuffer {
    private var values: [Int] = []
    mutating func append(_ pulses:Int) {
        guard pulses > 0 else { return }
        // At most one full 32-mark sweep, even during sustained fast rotation.
        if values.count >= 32 { values.removeFirst() }
        values.append(pulses)
    }
    mutating func take() -> Int? { values.isEmpty ? nil : values.removeFirst() }
}

struct FeedbackRule: Codable, Equatable {
    var pulses: Int
    var spacing = 1

    static func validSpacing(_ value:Int) -> Int { [1,2,3,4,6].contains(value) ? value : 1 }
    var bounded: Self {
        Self(pulses:min(3,max(0,pulses)),spacing:Self.validSpacing(spacing))
    }
}
enum FeedbackEvent {
    static let minimum = "Volume minimum"
    static let maximum = "Volume maximum"
    static let highlight = "Menu navigation"
    static let confirm = "Menu confirmation"
    static let special = [minimum,maximum,highlight,confirm]
    static let actions = Action.allCases.filter { $0 != .none }
    static let standardKeys = Set(actions.map(\.rawValue) + special)
    // Only actual level transitions count toward the profile's feedback interval.
    static func volume(from: Double, to: Double, mode: VolumeStep, everyMark:Bool = false, emit: (String?) -> Void) {
        let tolerance = 0.0001
        guard (0...1).contains(from), (0...1).contains(to), abs(from - to) > tolerance else { return }
        if mode != .curve {
            // A keyboard or external mixer may have left the volume between ticks.
            // Count marks in the direction of travel, excluding the starting mark.
            let start = to > from ? floor((from+tolerance)*mode.ticks) : ceil((from-tolerance)*mode.ticks)
            let end = to > from ? floor((to+tolerance)*mode.ticks) : ceil((to-tolerance)*mode.ticks)
            let crossed = Int(abs(end-start))
            guard crossed > 0 else { return }
            if everyMark { for _ in 1..<crossed { emit(nil) } }
        }
        if to <= 0 { emit(minimum); return }
        if to >= 1 { emit(maximum); return }
        emit(nil)
    }
}
extension Profile {
    func rule(_ key:String, base:HapticMode) -> FeedbackRule {
        feedback?[key] ?? FeedbackRule.fallback(key,base:base)
    }
}
extension FeedbackRule {
    static func fallback(_ key:String, base:HapticMode) -> FeedbackRule {
        switch key {
        case Action.none.rawValue, Action.up.rawValue, Action.down.rawValue: return FeedbackRule(pulses:0)
        case FeedbackEvent.minimum,FeedbackEvent.maximum,FeedbackEvent.confirm: return FeedbackRule(pulses:2)
        case FeedbackEvent.highlight: return FeedbackRule(pulses:1)
        default: return FeedbackRule(pulses:base.pulses,spacing:base.spacing)
        }
    }
}
struct FeedbackCadence {
    private var lastProfile = ""
    private var lastKey = ""
    private var count = 0
    mutating func shouldPlay(_ id:String,_ key:String,_ rule:FeedbackRule,rotating:Bool) -> Bool {
        if id != lastProfile || key != lastKey || !rotating { count = 0 }
        lastProfile = id
        lastKey = key
        guard rule.pulses > 0 else { return false }
        if !rotating { return true }
        count += 1
        guard count >= rule.spacing else { return false }
        count = 0
        return true
    }
}
