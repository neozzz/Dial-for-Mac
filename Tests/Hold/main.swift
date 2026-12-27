import ServiceManagement
import SwiftUI
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
controller.configureGestures()
let reader = controller.input
func report(_ button: UInt8, _ step: UInt8 = 0) {
    [1,button,step,0].withUnsafeBufferPointer { reader.process($0,reportID:1) }
}
func waitFor(_ seconds:Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
let p = controller.active
precondition(p.map[.hold] == .menu && reader.holdSettings() == HoldSettings())
report(1)
waitFor(0.35)
precondition(controller.wheel.selection == nil)
waitFor(0.35)
precondition(controller.wheel.selection?.preview == false)
let panel = app.windows.first { $0 is NSPanel && $0.isVisible }!
precondition(panel.frame.width == p.wheelSize && !panel.isKeyWindow)
report(1,1)
precondition(controller.wheel.selection?.index == 1)
report(0)
precondition(controller.wheel.selection?.index == 1)
report(1)
waitFor(0.65)
report(0)
precondition(controller.wheel.selection == nil)
reader.holdSettings = { HoldSettings(duration:0.25,onRelease:true) }
report(1)
waitFor(0.35)
precondition(controller.wheel.selection == nil)
report(0)
precondition(controller.wheel.selection?.preview == false)
controller.wheel.close()
var events:[Gesture] = []
reader.onEvent = { events.append($0) }
reader.holdSettings = { HoldSettings(duration:0.25) }
report(1)
report(0)
report(1)
report(1,255)
waitFor(0.35)
report(0)
report(1)
controller.changed()
waitFor(0.35)
report(0)
precondition(events == [.press,.heldLeft])
report(1)
waitFor(0.35)
precondition(events.last == .hold)
report(0)
precondition(events == [.press,.heldLeft,.hold])
print("Timer, release, cancellation, short press and held rotation passed")
var presses: [Bool] = []
reader.onButton = { presses.append($0) }
controller.enabled = false
report(1)
controller.enabled = true
report(0)
precondition(events == [.press,.heldLeft,.hold])
report(1)
reader.stop()
waitFor(0.35)
report(0)
precondition(events == [.press,.heldLeft,.hold] && presses == [true,false,true,false])
reader.onButton = { _ in }
print("Held button cancellation when resuming and stopping input passed")
controller.syncVolume(0.625)
precondition(controller.live && controller.previewLevel == 0.625)
precondition(abs(controller.curve.level(controller.previewPosition/48)-0.625) < 1e-8)
controller.testing = true
controller.previewPosition = 0
controller.syncVolume(0.875)
precondition(controller.previewLevel == 0)
controller.testing = false
controller.syncVolume(0.875)
precondition(controller.live && controller.previewLevel == 0.875)
controller.syncVolume(0.375)
precondition(controller.live && controller.previewLevel == 0.375)
print("Live volume and silent testing passed")
controller.selected = "*"
controller.selected = nil
precondition(controller.previewProfile.id == "*")
controller.testing = true
controller.settingsTab = .haptics
precondition(!controller.testing)
controller.settingsTab = .setup
controller.settingsTab = .volume
controller.testing = true
controller.selected = "*"
precondition(!controller.testing)
print("Settings navigation and silent mode cleanup passed")
let editor = NSHostingView(rootView: Preferences(model:controller))
let host = NSWindow(contentRect:NSRect(x:0,y:0,width:810,height:710),styleMask:.borderless,backing:.buffered,defer:false)
host.contentView = editor
let initial = try JSONEncoder().encode(controller.previewProfile)
for tab in ProfileTab.allCases {
    controller.profileTab = tab
    waitFor(0.1)
    editor.layoutSubtreeIfNeeded()
    precondition(editor.bounds.width > 0 && controller.selected == "*")
    let bitmap = editor.bitmapImageRepForCachingDisplay(in:editor.bounds)!
    editor.cacheDisplay(in:editor.bounds,to:bitmap)
    print("Rendered",tab.rawValue,bitmap.pixelsWide,bitmap.pixelsHigh)
}
let original = try JSONDecoder().decode(Profile.self,from:initial)
precondition(original.items == controller.previewProfile.items && original.map == controller.previewProfile.map)
let keyEvent = NSEvent.keyEvent(with:.keyDown, location:.zero,modifierFlags:[.command,.shift],timestamp:0,windowNumber:0,context:nil,characters:"K",charactersIgnoringModifiers:"k",isARepeat:false,keyCode:40)!
let originalShortcut = RecordedShortcut(event:keyEvent)!
var localized = Profile()
localized.shortcuts = [originalShortcut]
let draft = AppearanceDraft(originalShortcut.action,profile:localized)
precondition(draft.originalTitle == "⇧⌘K")
draft.name = "  Комментарий  "
draft.query = "pencil"
precondition(draft.matches.contains("pencil"))
draft.symbol = "pencil"
draft.apply(to:&localized)
localized.items = [originalShortcut.action]
localized.map[.press] = originalShortcut.action
let stored = try JSONEncoder().encode(localized)
let decoded = try JSONDecoder().decode(Profile.self,from:stored)
let selectedAction = decoded.items[0]
precondition(decoded.title(selectedAction) == "Комментарий" && decoded.symbol(selectedAction) == "pencil")
precondition(decoded.map[.press] == selectedAction)
var updatedShortcut = originalShortcut
updatedShortcut.inheritAppearance(from:localized.shortcuts![0])
precondition(updatedShortcut == localized.shortcuts![0])
draft.reset()
draft.apply(to:&localized)
precondition(localized.shortcuts![0] == originalShortcut)
print("Display names, SF Symbols, references and fallback passed")

var music = Profile()
let playDraft = AppearanceDraft(.play,profile:music)
playDraft.name = " Музыка "
playDraft.symbol = "music.note"
playDraft.apply(to:&music)
let restoredMusic = try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(music))
precondition(restoredMusic.menuTitle(.play) == "Музыка" && restoredMusic.symbol(.play) == "music.note")
precondition(restoredMusic.title(.play) == Action.play.rawValue && restoredMusic.items.first == .play)
precondition(Profile().menuTitle(.play) == Action.play.rawValue)
playDraft.reset()
playDraft.apply(to:&music)
precondition(music.menuAppearance == nil && music.symbol(.play) == Action.play.symbol)
print("Built-in name, icon, profile isolation, original action and reset passed")

let previousTheme = controller.theme
for (theme, name) in [(AppTheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua), (.system, nil)] as [(AppTheme, NSAppearance.Name?)] {
    let parent = controller.themeMenuItem()
    let menu = parent.submenu!
    let entry = menu.items.first { ($0.representedObject as? String) == theme.rawValue }!
    precondition(app.sendAction(entry.action!, to: entry.target, from: entry))
    precondition(controller.theme == theme && AppTheme.saved() == theme)
    precondition(app.appearance?.name == name)
    let updated = controller.themeMenuItem()
    let checked = updated.submenu!.items.filter { $0.state == .on }
    precondition(checked.count == 1 && checked[0].title == theme.title)
}
controller.theme = previousTheme
print("Theme menu, checkmarks, app appearance and stored selection passed")

final class MenuLoginService: LoginService {
    var status = SMAppService.Status.notRegistered
    func register() throws { status = .enabled }
    func unregister() throws { status = .notRegistered }
}
let service = MenuLoginService()
let login = LoginItemState(service: service)
let entry = login.menuItem()
precondition(entry.state == .off && entry.title == tr("Launch at login"))
precondition(app.sendAction(entry.action!, to: entry.target, from: entry))
precondition(login.enabled && entry.state == .on && login.menuItem().state == .on)
precondition(app.sendAction(entry.action!, to: entry.target, from: entry))
precondition(!login.enabled && entry.state == .off)
service.status = .enabled
precondition(login.menuItem().state == .on)
login.setEnabled(false)
precondition(login.menuItem().state == .off)
print("Login item menu action, settings sync and external changes passed")

controller.bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
let dialMenu = NSMenu()
controller.bar.menu = dialMenu
controller.menuNeedsUpdate(dialMenu)
let groups = dialMenu.items.split(whereSeparator: { $0.isSeparatorItem })
precondition(groups.count == 7 && groups.last?.last?.title == tr("Quit Dial"))
let show = groups[1].first!
precondition(show.title == tr("Show Dial"))
controller.selected = "*"
controller.profileTab = .radial
precondition(app.sendAction(show.action!,to:show.target,from:show))
let shown = controller.window!
shown.close()
precondition(app.sendAction(show.action!,to:show.target,from:show))
precondition(controller.window === shown && shown.isVisible)
precondition(controller.selected == "*" && controller.profileTab == .radial)
controller.showHelp()
shown.close()
controller.showDial()
precondition(controller.selected == nil && controller.settingsTab == .help && shown.isVisible)
shown.close()
NSStatusBar.system.removeStatusItem(controller.bar)
print("Menu grouping and Show Dial window restoration passed")

func checkProfileBindings() {
    let saved = UserDefaults.standard.data(forKey:"profiles")
    defer { UserDefaults.standard.set(saved,forKey:"profiles") }
    var first = Profile()
    first.id = "first.app"
    var last = Profile()
    last.id = "last.app"
    controller.profiles = [Profile(), first, last]
    controller.selected = last.id
    let removed = controller.binding(for:first)
    let surviving = controller.binding(for:last)
    controller.removeProfile(first.id)
    removed.wrappedValue.menuScale = 1.8
    precondition(surviving.wrappedValue.menuScale == nil)
    surviving.wrappedValue.menuScale = 1.2
    precondition(controller.profiles[1].id == last.id && controller.profiles[1].wheelScale == 1.2)
    controller.removeProfile(last.id)
    precondition(surviving.wrappedValue.id == last.id && controller.selected == "*")
}
checkProfileBindings()
print("Profile bindings survive index shifts and ignore edits after deletion")
