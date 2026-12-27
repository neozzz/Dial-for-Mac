import Cocoa
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let menu = RadialMenu()
var chosen: [Action] = []
var feedback: [String] = []
func openPreview(_ profile:Profile = Profile()) {
    menu.show(profile,preview:true,feedback:{feedback.append($0)},perform:{chosen.append($0)})
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    precondition(app.windows.contains { $0 is NSPanel && $0.isVisible && !$0.isKeyWindow && $0.frame.width == profile.wheelSize })
}
openPreview()
menu.turn(-1)
precondition(menu.selection?.action == .next)
menu.turn(1)
menu.turn(1)
precondition(feedback == Array(repeating:FeedbackEvent.highlight,count:3))
menu.turn(1)
precondition(menu.selection != nil && menu.selection?.action == nil)
menu.confirm()
precondition(chosen.isEmpty && menu.selection == nil)
openPreview()
menu.turn(1)
menu.confirm()
precondition(menu.selection == nil && chosen == [.mute])
print("Panel, cancellation, navigation feedback and confirmation passed")

for scale in [0.75,1.25,2.0] {
    var profile = Profile()
    profile.menuScale = scale
    let saved = try JSONEncoder().encode(profile)
    let restored = try JSONDecoder().decode(Profile.self,from:saved)
    precondition(restored.wheelScale == scale && restored.wheelSize == 176 * scale)
    openPreview(restored)
    menu.close()
}
print("Menu scale persistence and panel sizes passed")
