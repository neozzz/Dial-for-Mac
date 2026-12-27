import Foundation
import ServiceManagement
var decoder = DialDecoder()
func check(_ down: UInt8, _ step: UInt8, _ time: Double, _ expected: [Gesture]) {
    let events = [1,down,step,0].withUnsafeBufferPointer {
        decoder.decode($0,reportID:1,now:time)
    }
    precondition(events == expected)
}
check(0,1,0,[.right])
check(0,255,1,[.left])
check(1,0,2,[])
check(0,0,2.1,[.press])
check(1,0,3,[])
check(0,0,4,[.hold])
check(1,1,5,[.heldRight])
check(1,255,6,[.heldLeft])
check(0,0,7,[])
let profile = Profile()
let saved = try JSONEncoder().encode(profile)
let restored = try JSONDecoder().decode(Profile.self,from:saved)
precondition(profile.map == restored.map && profile.items == restored.items)
print("Six gestures, release suppression and profile round trip passed")
check(1,0,8,[])
for i in 1...10 {
    check(1,1,8 + Double(i)/10,[.heldRight])
    precondition(decoder.isDown)
}
check(0,0,10,[])
precondition(!decoder.isDown)
for curve in VolumeCurve.allCases {
    var v = 0.0
    for _ in 1...48 {
        let next = curve.step(v,1)
        precondition(next > v && abs(curve.step(next,-1)-v) < 1e-6)
        v = next
    }
    precondition(abs(v-1)<1e-6 && curve.step(1,1)==1 && curve.step(0,-1)==0)
}
precondition(VolumeCurve.logarithmic.level(0.5) < VolumeCurve.linear.level(0.5))
print("Hold and volume tests passed. Current output supports curves:",OutputVolume.access() != nil)
for curve in VolumeCurve.allCases {
    for x in [0.0,1.0] {
        let p = curvePoint(curve,position:x,size:CGSize(width:116,height:64))
        precondition((6...110).contains(p.x) && (6...58).contains(p.y))
    }
    for gain in [0.25,1.0,2.0] {
        for boost in [0.0,0.5,1.0] {
            var tracker = RotationTracker()
            let settings = RotationSettings(sensitivity:gain,acceleration:boost)
            let first = tracker.steps(1,at:1,settings:settings)
            let fast = tracker.steps(1,at:1.02,settings:settings)
            let slow = tracker.steps(1,at:1.3,settings:settings)
            let reverse = tracker.steps(-1,at:1.31,settings:settings)
            precondition(first == gain && fast == gain*(1+boost) && slow == gain && reverse == -gain)
            precondition(abs(curve.step(curve.level(0.5),fast)-curve.level(0.5+fast/48)) < 1e-8)
        }
    }
}
print("Endpoint bounds and rotation tests passed")
let original: [UInt8] = [1,36,0,0,1,5,80,0]
precondition(HapticMode(enabled:false).report(original:original) == [1,36,0,0,2,5,80,0])
precondition(HapticMode(pulses:3).report(original:original) == [1,36,0,0,2,5,80,0])
precondition(HapticMode(spacing:3).report(original:original)[4] == 2)
print("Haptic reports passed")
var custom = profile
custom.id = "test"
custom.feedback = [Action.louder.rawValue:FeedbackRule(pulses:3,spacing:2)]
let copy = try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(custom))
let base = HapticMode()
let key = Action.louder.rawValue
let rule = copy.rule(key,base:base)
precondition(rule == FeedbackRule(pulses:3,spacing:2))
precondition(restored.rule(key,base:base).pulses == 1)
precondition(restored.rule(Action.up.rawValue,base:base).pulses == 0)
precondition(copy.rule(FeedbackEvent.confirm,base:base).pulses == 2)
var cadence = FeedbackCadence()
precondition(!cadence.shouldPlay("a",key,rule,rotating:true))
precondition(!cadence.shouldPlay("b",key,rule,rotating:true))
precondition(cadence.shouldPlay("b",key,rule,rotating:true))
precondition(cadence.shouldPlay("b",key,rule,rotating:false))
print("Profile, cadence, volume limits and menu checks passed")
var wheel = WheelSelection(profile:copy,preview:true)
wheel.turn(-1)
precondition(wheel.action == copy.items.last)
wheel.turn(1)
precondition(wheel.index == 0)
wheel.turn(1)
precondition(wheel.action == copy.items[1])
custom.items = [.zoomIn]
wheel = WheelSelection(profile:custom,preview:false)
wheel.turn(-1)
precondition(wheel.action == nil)
wheel.turn(1)
precondition(wheel.action == .zoomIn)
for n in 1...14 {
    custom.items = Array(Action.allCases.prefix(n))
    let ring = WheelSelection(profile:custom,preview:true)
    precondition(ring.offset(at:ring.closeIndex) == CGSize(width:0,height:60.5))
    precondition((0..<ring.count).compactMap { ring.item(at:$0) } == custom.items)
}
print("Radial menu wraparound and profile tests passed")
custom.items = [.next,.play,.mute,.back]
let preview = WheelSelection.sample(custom,selected:.mute)
precondition(preview.action == .mute && preview.index == 3)
custom.items.reverse()
precondition(WheelSelection.sample(custom,selected:.mute).index == 1)
precondition(WheelSelection.sample(custom,selected:nil).action == nil)
custom.items.removeAll { $0 == .mute }
precondition(WheelSelection.sample(custom,selected:.mute).action == custom.items.first)
print("Preview selection, reorder, close and removal passed")
for mode in VolumeStep.allCases {
    for curve in VolumeCurve.allCases {
        var motion = VolumeMotion()
        var v = 0.0
        for i in 1...192 {
            v = motion.advance(v,steps:0.25,device:1,mode:mode,curve:curve)
            let expected = mode.quantize(curve.level(Double(i)/192))
            precondition(abs(v-expected) < 1e-8)
        }
        for _ in 1...12 { v = motion.advance(v,steps:-4,device:1,mode:mode,curve:curve) }
        precondition(v < 1e-8)
        v = motion.advance(0.75,steps:3,device:1,mode:mode,curve:curve)
        precondition(v > 0.75)
        precondition(motion.advance(0.26,steps:-0.25,device:2,mode:mode,curve:curve) <= 0.26)
    }
}
print("Quantized curves, accumulation, acceleration and resync passed")
for mode in VolumeStep.allCases {
    for curve in VolumeCurve.allCases {
        var motion = VolumeMotion()
        var level = 0.0
        var hits = [String?]()
        for direction in [1.0,-1.0] {
            for _ in 0..<200 {
                let next = motion.advance(level,steps:0.25*direction,device:1,mode:mode,curve:curve)
                let count = hits.count
                FeedbackEvent.volume(from:level,to:next,mode:mode) { hits.append($0) }
                precondition(hits.count == count + (abs(next-level) > 0.0001 ? 1 : 0))
                level = next
            }
        }
        if mode != .curve { precondition(hits.count == Int(mode.ticks)*2) }
        precondition(hits.compactMap{$0} == [FeedbackEvent.maximum, FeedbackEvent.minimum])
    }
}
var signals = 0
for v in [0.5,0.500001,0.49,0.51,0.53125,0.75] {
    FeedbackEvent.volume(from:0.5,to:v,mode:.half) { _ in signals += 1 }
}
precondition(signals == 2)
print("Haptics: snapped steps, continuous mode, reversal, readback rounding and limits passed")
func volumeSignals(_ from:Double, _ to:Double, _ grid:VolumeStep, each:Bool = true) -> [String?] {
    var result = [String?]()
    FeedbackEvent.volume(from:from,to:to,mode:grid,everyMark:each) { result.append($0) }
    return result
}
precondition(volumeSignals(0.25,0.375,.half) == [nil,nil,nil,nil])
precondition(volumeSignals(0.375,0.25,.full) == [nil,nil])
precondition(volumeSignals(0.25,0.375,.half,each:false) == [nil])
precondition(volumeSignals(0.25,0.375,.curve) == [nil])
precondition(volumeSignals(0.5,0.5,.half).isEmpty)
precondition(volumeSignals(0.875,1,.half) == [nil,nil,nil,FeedbackEvent.maximum])
precondition(volumeSignals(0.125,0,.full) == [nil,FeedbackEvent.minimum])
for grid in [VolumeStep.half,.full] {
    for a in 0...Int(grid.ticks) {
        for b in 0...Int(grid.ticks) {
            precondition(volumeSignals(Double(a)/grid.ticks,Double(b)/grid.ticks,grid).count == abs(b-a))
        }
    }
}
var marks = MarkBuffer()
for n in [1,0,1,2] { marks.append(n) }
precondition([marks.take(),marks.take(),marks.take(),marks.take()] == [1,1,2,nil])
for _ in 0..<40 { marks.append(1) }
marks.append(3)
for _ in 0..<31 { precondition(marks.take() == 1) }
precondition(marks.take() == 3 && marks.take() == nil)
print("All 1378 grid transitions, boundary patterns and pulse buffer passed")
precondition(volumeSignals(0.51,0.5,.half) == [nil])
precondition(volumeSignals(0.49,0.5,.full) == [nil])
precondition(volumeSignals(0.49,0.5625,.half) == [nil,nil,nil])
precondition(volumeSignals(0.510,0.4375,.half) == [nil,nil,nil])
precondition(volumeSignals(0.499999,0.53125,.half) == [nil])
precondition(volumeSignals(.nan,0.5,.full).isEmpty)
print("Off-grid volume changes and readback tolerance passed")

import Cocoa
func recorded(_ code:UInt16,_ chars:String,_ flags:NSEvent.ModifierFlags) -> RecordedShortcut? {
    RecordedShortcut(event:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:1,windowNumber:0,context:nil,characters:chars,charactersIgnoringModifiers:chars,isARepeat:false,keyCode:code)!)
}
let combo = recorded(1,"s",[.command,.shift])!
precondition(combo.label == "⇧⌘S")
precondition(recorded(53,"",[]) == nil && recorded(1,"s",[]) == nil)
precondition(recorded(123,"",[])?.label == "←")
let pair = combo.events()
precondition(pair.map(\.type) == [.keyDown,.keyUp])
precondition(pair.allSatisfy{$0.flags == [.maskCommand,.maskShift] && $0.getIntegerValueField(.keyboardEventKeycode) == 1})
var sourceProfile = Profile()
sourceProfile.shortcuts = [combo]
sourceProfile.map[.press] = combo.action
sourceProfile.items.append(combo.action)
let encodedProfile = try JSONEncoder().encode(sourceProfile)
var savedProfile = try JSONDecoder().decode(Profile.self,from:encodedProfile)
precondition(savedProfile.title(savedProfile.map[.press]!) == combo.label)
precondition(savedProfile.items.last == combo.action)
var replacement = recorded(0,"a",[.option,.control])!
replacement.id = combo.id
savedProfile.shortcuts = [replacement]
precondition(savedProfile.title(combo.action) == "⌃⌥A" && sourceProfile.title(combo.action) == "⇧⌘S")
savedProfile.removeShortcut(combo.action)
precondition(savedProfile.map[.press] == Action.none && !savedProfile.items.contains(combo.action))
precondition(sourceProfile.withoutShortcuts.shortcuts?.isEmpty == true)
let legacy = try JSONDecoder().decode(Action.self,from:Data("\"Volume up\"".utf8))
precondition(legacy == .louder)
print("Shortcut recording, key pair, isolation, editing, deletion and legacy decoding passed")

func testProfileRecovery() throws {
    let suite = "DialRecovery." + UUID().uuidString
    let defaults = UserDefaults(suiteName:suite)!
    defer { defaults.removePersistentDomain(forName:suite) }
    for data in [Data("[]".utf8),Data("bad".utf8)] {
        defaults.set(data,forKey:"profiles")
        precondition(Profile.load(from:defaults).map(\.id) == ["*"])
    }
    var app = Profile()
    app.id = "test.app"
    app.shortcuts = [combo,combo]
    app.menuHold = HoldSettings(duration:-2)
    app.feedback = [combo.action.rawValue:FeedbackRule(pulses:Int.max,spacing:-2)]
    app.items = [.play,.play,.menu,.none,combo.action]
    app.map[.press] = Action(rawValue:"shortcut:deleted")
    let appData = try JSONEncoder().encode(app)
    let onlyApp = Data("[".utf8) + appData + Data("]".utf8)
    defaults.set(onlyApp,forKey:"profiles")
    precondition(Profile.load(from:defaults).map(\.id) == ["*","test.app"])
    var fallback = Profile()
    fallback.map[.press] = .mute
    fallback.items = []
    let fallbackData = try JSONEncoder().encode(fallback)
    let corrupt = Data("[".utf8) + appData + Data(",null,".utf8) + fallbackData + Data(",".utf8) + appData + Data("]".utf8)
    defaults.set(corrupt,forKey:"profiles")
    let loaded = Profile.load(from:defaults)
    precondition(defaults.data(forKey:"profilesBeforeRecovery") == corrupt)
    precondition(loaded.map(\.id) == ["*","test.app"])
    precondition(loaded[0].map[.press] == .mute && loaded[0].items == Profile().items)
    precondition(loaded[1].items == [.play,combo.action] && loaded[1].shortcuts == [combo])
    precondition(loaded[1].map[.press] == Action.none && loaded[1].menuHold?.duration == 0.25)
    precondition(loaded[1].feedback?[combo.action.rawValue] == FeedbackRule(pulses:3))
    precondition(HapticMode(pulses:Int.min).pulseReport[1] == 0)
    precondition(HapticMode(pulses:Int.max).pulseReport[1] == 2)
    precondition(RotationSettings(sensitivity:-1,acceleration:100).bounded == RotationSettings(sensitivity:0.25,acceleration:1))
}
try testProfileRecovery()
print("Damaged profile recovery, stable IDs, valid controls and shortcut references passed")
for n in 1...14 {
    var p = Profile()
    p.items = Array(Action.allCases.prefix(n))
    let grid = WheelSelection(profile:p,preview:true)
    for i in 0..<grid.count {
        for j in 0..<grid.count {
            let from = grid.offset(at:i), to = grid.offset(at:j)
            let slot = grid.destination(from:i,translation:CGSize(width:to.width-from.width,height:to.height-from.height))
            precondition(slot == (j == grid.closeIndex ? nil : j))
            if i == j || i == grid.closeIndex || j == grid.closeIndex {
                precondition(grid.reordered(from:i,to:j) == nil)
                continue
            }
            var changed = p
            changed.items = grid.reordered(from:i,to:j)!
            let after = WheelSelection(profile:changed,preview:true)
            precondition(Set(changed.items) == Set(p.items) && after.item(at:j) == grid.item(at:i))
            precondition(after.offset(at:after.closeIndex) == CGSize(width:0,height:60.5))
        }
    }
}
print("All drag positions and fixed close slot passed")
var editMenu = sourceProfile
let originalMap = editMenu.map
precondition(editMenu.editMenuItem(.play,replacingWith:.zoomIn))
precondition(editMenu.items.first == .zoomIn && editMenu.map == originalMap)
precondition(!editMenu.editMenuItem(.zoomIn,replacingWith:.mute))
precondition(!editMenu.editMenuItem(.zoomIn,replacingWith:.menu))
precondition(editMenu.editMenuItem(combo.action,replacingWith:nil))
precondition(editMenu.shortcut(combo.action) == combo && editMenu.map == originalMap)
precondition(editMenu.editMenuItem(.zoomIn,replacingWith:combo.action))
editMenu.items = [.mute]
precondition(!editMenu.editMenuItem(.mute,replacingWith:nil))
print("Context menu replacement, removal, shortcut retention and last item passed")
for n in 1...14 {
    var ringProfile = Profile()
    ringProfile.items = Array(Action.allCases.prefix(n))
    let grid = WheelSelection(profile:ringProfile,preview:true)
    for i in 0..<grid.count {
        for j in 0..<grid.count {
            guard let swapped = grid.reordered(from:i,to:j) else { continue }
            precondition(zip(swapped,ringProfile.items).filter { $0 != $1 }.count == 2)
        }
        let r = grid.offset(at:i), next = grid.offset(at:(i+1)%grid.count)
        precondition(abs(hypot(next.width-r.width,next.height-r.height)-121*sin(.pi/Double(grid.count))) < 0.0001)
        if n == 14 { continue }
        var p = ringProfile
        let added = Action.allCases[n]
        p.items = grid.inserting(added,gap:i)!
        var expected = grid.clockwiseItems
        expected.insert(added,at:i)
        precondition(WheelSelection(profile:p,preview:true).clockwiseItems == expected)
        precondition(p.editMenuItem(added,replacingWith:nil) && p.items == ringProfile.items)
    }
}
print("Pair swaps, equal spacing, insertion in every gap and inverse removal passed")

var iconProfile = sourceProfile
precondition(iconProfile.symbol(combo.action) == "keyboard")
iconProfile.shortcuts?[0].symbolName = "missing.dial.symbol"
precondition(iconProfile.symbol(combo.action) == "keyboard")
let iconDraft = AppearanceDraft(combo.action,profile:iconProfile)
precondition(iconDraft.originalSymbol == "keyboard" && iconDraft.matches.contains("keyboard"))
iconDraft.symbol = "pencil"
iconDraft.apply(to:&iconProfile)
precondition(iconProfile.symbol(combo.action) == "pencil")
iconDraft.reset()
iconDraft.apply(to:&iconProfile)
precondition(iconProfile.symbol(combo.action) == "keyboard")
print("Default, invalid, custom and reset shortcut icons passed")
var styledProfile = sourceProfile
let shortcutDraft = AppearanceDraft(combo.action,profile:styledProfile)
for (query, symbol) in [("ноутбук","laptopcomputer"),("tablet","ipad"),("телефон","iphone"),("table","table.furniture")] {
    shortcutDraft.query = query
    precondition(shortcutDraft.matches.contains(symbol),symbol)
    shortcutDraft.symbol = symbol
    shortcutDraft.apply(to:&styledProfile)
    let decoded = try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(styledProfile))
    precondition(decoded.symbol(combo.action) == symbol)
    var newKeys = replacement
    newKeys.inheritAppearance(from:decoded.shortcut(combo.action)!)
    precondition(newKeys.validSymbol == symbol)
}
print("Shortcut icon persistence and search passed, symbols:",AppearanceDraft.symbols.count)

let feedbackDevice = Haptics()
var globalProfile = sourceProfile
let shortcutKey = combo.action.rawValue
let builtInKey = Action.louder.rawValue
globalProfile.feedback = [builtInKey:FeedbackRule(pulses:2),shortcutKey:FeedbackRule(pulses:3)]
UserDefaults.standard.removeObject(forKey:"standardFeedback")
feedbackDevice.loadRules(from:globalProfile)
precondition(FeedbackEvent.standardKeys.count == 19 && !FeedbackEvent.standardKeys.contains(shortcutKey))
precondition(feedbackDevice.standardRules == [builtInKey:FeedbackRule(pulses:2)])
var otherProfile = globalProfile
otherProfile.id = "test.app"
otherProfile.feedback?[builtInKey] = FeedbackRule(pulses:0)
let feedbackDraft = AppearanceDraft(combo.action,profile:otherProfile)
precondition(feedbackDraft.rules[shortcutKey]?.pulses == 3)
feedbackDraft.rules[shortcutKey] = FeedbackRule(pulses:0)
precondition(feedbackDevice.resolvedRule(otherProfile,shortcutKey).pulses == 3)
feedbackDraft.apply(to:&otherProfile)
precondition(feedbackDevice.resolvedRule(otherProfile,shortcutKey).pulses == 0)
precondition(feedbackDevice.resolvedRule(globalProfile,shortcutKey).pulses == 3)
precondition(feedbackDevice.resolvedRule(otherProfile,builtInKey).pulses == 2)
feedbackDevice.standardRules = [:]
feedbackDevice.loadRules(from:globalProfile)
precondition(feedbackDevice.customRule(otherProfile,builtInKey) == nil)
feedbackDraft.rules.removeAll()
feedbackDraft.apply(to:&otherProfile)
precondition(feedbackDevice.customRule(otherProfile,shortcutKey) == nil)
print("Standard feedback migration, shortcut isolation, draft, save and reset passed")

let pulseTester = Haptics()
precondition(!pulseTester.canTest(0) && !pulseTester.canTest(4))
if pulseTester.mode.enabled {
    for count in 1...3 {
        precondition(pulseTester.canTest(count))
        pulseTester.test(count)
        precondition(pulseTester.testMessage != nil)
        pulseTester.cancelTest()
        precondition(pulseTester.testMessage == nil)
    }
}
pulseTester.test(0)
precondition(pulseTester.testMessage == nil)
print("Feedback test availability and wake cancellation passed")

let themeSuite = "DialThemeTests." + UUID().uuidString
let themeDefaults = UserDefaults(suiteName:themeSuite)!
themeDefaults.set("unknown",forKey:AppTheme.key)
precondition(AppTheme.saved(in:themeDefaults) == .system)
for choice in AppTheme.allCases {
    choice.save(in:themeDefaults)
    precondition(AppTheme.saved(in:themeDefaults) == choice)
}
AppTheme.system.save(in:themeDefaults)
precondition(themeDefaults.object(forKey:AppTheme.key) == nil)
themeDefaults.removePersistentDomain(forName:themeSuite)
print("Theme persistence, system reset and invalid value fallback passed")

final class TestLoginService: LoginService {
    var status = SMAppService.Status.notRegistered
    var nextStatus = SMAppService.Status.enabled
    var fail = false
    var registrations = 0
    func register() throws {
        registrations += 1
        if fail { throw CocoaError(.fileWriteNoPermission) }
        status = nextStatus
    }
    func unregister() throws {
        if fail { throw CocoaError(.fileWriteNoPermission) }
        status = .notRegistered
    }
}
let loginService = TestLoginService()
let login = LoginItemState(service:loginService)
login.refresh()
precondition(!login.enabled && loginService.registrations == 0)
login.setEnabled(true)
login.setEnabled(true)
precondition(login.enabled && loginService.registrations == 1)
loginService.fail = true
login.setEnabled(false)
precondition(login.enabled && login.error != nil)
loginService.fail = false
login.setEnabled(false)
precondition(!login.enabled && login.error == nil)
loginService.nextStatus = .requiresApproval
login.setEnabled(true)
login.setEnabled(true)
precondition(!login.enabled && login.status == .requiresApproval && loginService.registrations == 2)
loginService.status = .enabled
login.refresh()
precondition(login.enabled)
loginService.status = .notRegistered
login.refresh()
loginService.fail = true
login.setEnabled(true)
precondition(!login.enabled && login.error != nil)
print("Login registration, removal, approval, external changes and errors passed")
loginService.status = .notFound
loginService.fail = false
login.refresh()
precondition(!login.enabled && login.error == nil)
loginService.nextStatus = .enabled
login.setEnabled(true)
precondition(login.enabled && login.error == nil)

precondition(GitHubRelease.newer("v0.10.0", than:"0.9.9"))
precondition(!GitHubRelease.newer("v1.0.0", than:"1.0.0"))
precondition(!GitHubRelease.newer("v1.0.0", than:"1.0.1"))
for tag in ["v2.0.0-beta.1", "1.0", "v2..1", "2.0.0/path", "other", "-1.0.0"] {
    precondition(GitHubRelease.components(tag) == nil)
}
for response in [#"{"tag_name":"v1.0.0","draft":true,"prerelease":false}"#,
                 #"{"tag_name":"v1.0.0","draft":false,"prerelease":true}"#, "{}"] {
    precondition(GitHubRelease.version(from:Data(response.utf8)) == nil)
}
let now = Date()
precondition(UpdateChecker.delay(since:now.addingTimeInterval(-3600), now:now) == 82800)
precondition(UpdateChecker.delay(since:now.addingTimeInterval(-90000), now:now) == 0)
precondition(UpdateChecker.delay(since:now.addingTimeInterval(60), now:now) == 0)

final class TestReleaseProtocol: URLProtocol {
    static var requests = 0
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url == UpdateChecker.endpoint && request.httpMethod == "GET")
        Self.requests += 1
        let code = Self.requests == 1 ? 200 : 403
        let response = HTTPURLResponse(url:request.url!,statusCode:code,httpVersion:nil,headerFields:nil)!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data(#"{"tag_name":"v0.2.0","draft":false,"prerelease":false}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
let updateSuite = "DialUpdates." + UUID().uuidString
let updateDefaults = UserDefaults(suiteName:updateSuite)!
let config = URLSessionConfiguration.ephemeral
config.protocolClasses = [TestReleaseProtocol.self]
let testSession = URLSession(configuration:config)
let checker = UpdateChecker(defaults:updateDefaults,session:testSession,installed:"0.1.0")
func waitForUpdate() {
    let end = Date().addingTimeInterval(5)
    while checker.checking && Date() < end { RunLoop.main.run(until:Date().addingTimeInterval(0.01)) }
    precondition(!checker.checking)
}
checker.schedule()
precondition(!checker.automatic && !checker.checking)
checker.automatic = true
precondition(checker.checking)
var delivered = false
checker.check { delivered = true }
waitForUpdate()
precondition(delivered && checker.available == "v0.2.0" && TestReleaseProtocol.requests == 1)
let restoredChecker = UpdateChecker(defaults:updateDefaults,session:testSession,installed:"0.2.0")
restoredChecker.schedule()
precondition(restoredChecker.automatic && !restoredChecker.checking && restoredChecker.available == nil)
restoredChecker.automatic = false
checker.automatic = false
let previousCheck = checker.lastCheck
checker.check()
waitForUpdate()
precondition(checker.failed && checker.lastCheck == previousCheck && TestReleaseProtocol.requests == 2)
precondition(checker.available == nil && checker.latest == nil)
let afterFailure = UpdateChecker(defaults:updateDefaults,session:testSession,installed:"0.1.0")
precondition(afterFailure.available == nil)
precondition(GitHubRelease.components("v1.0." + String(repeating:"0",count:100)) == nil)
updateDefaults.removePersistentDomain(forName:updateSuite)
print("GitHub release parsing, scheduling, manual checks, persistence and HTTP errors passed")
