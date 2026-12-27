import SwiftUI

extension Action {
    var symbol: String {
        switch self {
        case .play: return "playpause.fill"
        case .mute: return "speaker.slash.fill"
        case .louder: return "speaker.wave.3.fill"
        case .quieter: return "speaker.wave.1.fill"
        case .next: return "forward.end.fill"
        case .previous: return "backward.end.fill"
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .menu: return "circle.grid.2x2"
        case .none: return "minus"
        default: return "keyboard"
        }
    }
}

extension Profile {
    func menuTitle(_ action:Action) -> String {
        menuAppearance?[action.rawValue]?.name ?? title(action)
    }
    func symbol(_ action:Action) -> String {
        if let name = menuAppearance?[action.rawValue]?.symbol,
           NSImage(systemSymbolName:name,accessibilityDescription:nil) != nil { return name }
        return shortcut(action)?.validSymbol ?? action.symbol
    }
}

struct WheelSelection {
    let profile: Profile
    let preview: Bool
    var index = 0
    var count: Int { profile.items.count + 1 }
    var closeIndex: Int { count / 2 }
    func item(at i: Int) -> Action? {
        guard (0..<count).contains(i), i != closeIndex else { return nil }
        return profile.items[i < closeIndex ? i : i - 1]
    }
    var action: Action? { item(at:index) }
    // Keep angles continuous across the top when the item count changes parity.
    func angle(at i: Int) -> Double {
        Double((i - closeIndex + count) % count) * 2 * Double.pi / Double(count)
    }
    func offset(at i: Int) -> CGSize {
        let angle = angle(at:i)
        return CGSize(width:-60.5*sin(angle),height:60.5*cos(angle))
    }
    // Gap zero follows the fixed close button clockwise. Preserve both
    // neighbours even when the close index shifts as the ring grows.
    var clockwiseItems: [Action] {
        (1..<count).compactMap { item(at:($0 + closeIndex) % count) }
    }
    private func ringOrder(_ clockwise:[Action]) -> [Action] {
        let pivot = clockwise.count / 2
        return Array(clockwise[pivot...] + clockwise[..<pivot])
    }
    func inserting(_ action:Action, gap:Int) -> [Action]? {
        guard (0..<count).contains(gap), profile.items.count < 14,
              profile.unusedMenuActions.contains(action) else { return nil }
        var ordered = clockwiseItems
        ordered.insert(action,at:gap)
        return ringOrder(ordered)
    }
    func removing(_ action:Action) -> [Action] {
        ringOrder(clockwiseItems.filter { $0 != action })
    }
    func reordered(from:Int,to:Int) -> [Action]? {
        guard from != to, (0..<count).contains(from), (0..<count).contains(to),
              from != closeIndex, to != closeIndex else { return nil }
        var result = profile.items
        result.swapAt(from < closeIndex ? from : from-1, to < closeIndex ? to : to-1)
        return result
    }
    func destination(from:Int,translation:CGSize) -> Int? {
        let start = offset(at:from)
        let x = start.width + translation.width
        let y = start.height + translation.height
        guard (38...86).contains(hypot(x,y)) else { return nil }
        func distance(_ slot:Int) -> CGFloat {
            let at = offset(at:slot)
            return hypot(x-at.width,y-at.height)
        }
        let nearest = (0..<count).min { distance($0) < distance($1) }
        return nearest == closeIndex ? nil : nearest
    }
    static func sample(_ profile:Profile, selected:Action?) -> WheelSelection {
        var wheel = WheelSelection(profile:profile,preview:true)
        if let selected {
            wheel.index = (0..<wheel.count).first { wheel.item(at:$0) == selected } ?? 0
        } else {
            wheel.index = wheel.closeIndex
        }
        return wheel
    }
    mutating func turn(_ direction:Int) {
        let n = count
        index = (index + direction % n + n) % n
    }
}

final class RadialMenu: ObservableObject {
    @Published private(set) var selection: WheelSelection?
    private var panel: NSPanel?
    private var timeout: Timer?
    private var monitors: [Any] = []
    private var feedback: ((String)->Void)?
    private var perform: ((Action)->Void)?

    func show(_ profile:Profile, preview:Bool, feedback:@escaping (String)->Void, perform:@escaping (Action)->Void) {
        close()
        guard !profile.items.isEmpty else { return }
        self.feedback = feedback
        self.perform = perform
        selection = WheelSelection(profile:profile,preview:preview)
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        let bounds = screen?.visibleFrame ?? NSRect(x:0,y:0,width:800,height:600)
        let size = profile.wheelSize
        let rect = NSRect(x:max(bounds.minX,min(pointer.x-size/2,bounds.maxX-size)),
                          y:max(bounds.minY,min(pointer.y-size/2,bounds.maxY-size)),width:size,height:size)
        let window = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:WheelView(menu:self))
        panel = window
        window.orderFrontRegardless()
        let clicks:NSEvent.EventTypeMask = [.leftMouseDown,.rightMouseDown,.otherMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching:clicks,handler:{ [weak self] _ in self?.close() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching:clicks.union(.keyDown),handler:{ [weak self] e in
            guard let self else { return e }
            if e.type == .keyDown {
                switch e.keyCode {
                case 53: self.close()
                case 36,76: self.confirm()
                case 123,126: self.turn(-1)
                case 124,125: self.turn(1)
                default: return e
                }
                return nil
            }
            if e.window !== self.panel { self.close() }
            return e
        }) { monitors.append(m) }
        refresh()
    }
    private func refresh() {
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval:15,repeats:false) { [weak self] _ in self?.close() }
    }
    func turn(_ direction:Int) {
        guard var current = selection else { return }
        current.turn(direction)
        refresh()
        guard current.index != selection?.index else { return }
        selection = current
        feedback?(FeedbackEvent.highlight)
    }
    func confirm(_ index:Int? = nil) {
        guard let current = selection else { return }
        let action = current.item(at:index ?? current.index)
        let callback = perform
        close()
        if let action { callback?(action) }
    }
    func close() {
        timeout?.invalidate()
        timeout = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        selection = nil
        feedback = nil
        perform = nil
    }
}

private extension View {
    @ViewBuilder func wheelGlass() -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular,in:Circle())
        } else {
            self.background(.regularMaterial,in:Circle())
        }
    }
}

private struct WheelView: View {
    @ObservedObject var menu: RadialMenu
    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { menu.close() }
            if let wheel = menu.selection {
                WheelFace(wheel:wheel) { menu.confirm($0) }
            }
        }.frame(width:menu.selection?.profile.wheelSize,height:menu.selection?.profile.wheelSize)
    }
}

private struct WheelDrag {
    let source:Int
    let offset:CGSize
    let target:Int?
}

extension Profile {
    var unusedMenuActions: [Action] {
        actions.filter { $0 != .menu && $0 != .none && !items.contains($0) }
    }
    @discardableResult
    mutating func editMenuItem(_ action:Action, replacingWith replacement:Action?) -> Bool {
        guard let index = items.firstIndex(of:action) else { return false }
        if let replacement {
            guard unusedMenuActions.contains(replacement) else { return false }
            items[index] = replacement
        } else {
            guard items.count > 1 else { return false }
            items = WheelSelection(profile:self,preview:true).removing(action)
        }
        return true
    }
}

struct WheelItemEditor {
    let insert: (Action,Int) -> Void
    let change: (Action,Action?) -> Void
    let appearance: (Action) -> Void
}

private struct WheelItemMenu: ViewModifier {
    let editor: WheelItemEditor?
    let item: Action?
    let profile: Profile
    func body(content: Content) -> some View {
        if let editor, let item {
            content.contextMenu {
                Menu(tr("Change action")) {
                    ForEach(profile.unusedMenuActions,id:\.self) { action in
                        Button { editor.change(item,action) } label: {
                            Label(profile.menuTitle(action),systemImage:profile.symbol(action))
                        }
                    }
                }.disabled(profile.unusedMenuActions.isEmpty)
                Button { editor.appearance(item) } label: {
                    Label(tr("Name & icon…"),systemImage:"pencil")
                }
                Divider()
                Button(role:.destructive) { editor.change(item,nil) } label: {
                    Label(tr("Remove from menu"),systemImage:"minus.circle")
                }.disabled(profile.items.count <= 1)
            }
        } else { content }
    }
}

private struct RingGaps: NSViewRepresentable {
    let wheel: WheelSelection
    let editor: WheelItemEditor
    let dragging: Bool

    func makeNSView(context:Context) -> GapView { GapView() }
    func updateNSView(_ view:GapView,context:Context) {
        if view.config?.wheel.profile.items != wheel.profile.items || dragging { view.hovered = nil }
        view.config = self
    }

    final class GapView: NSView {
        var config: RingGaps?
        private let hint = HoverHint.Anchor()
        var hovered: Int? {
            didSet {
                guard oldValue != hovered else { return }
                needsDisplay = true
                hint.dismiss()
                hint.removeFromSuperview()
                if hovered != nil {
                    hint.text = tr("Add an action here")
                    hint.frame = bounds
                    addSubview(hint)
                }
            }
        }
        private var tracking: NSTrackingArea?
        override var isFlipped: Bool { true }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(rect:.zero,options:[.activeInKeyWindow,.mouseEnteredAndExited,.mouseMoved,.inVisibleRect],owner:self)
            addTrackingArea(area)
            tracking = area
        }
        private func gap(_ point:NSPoint) -> Int? {
            guard let config, !config.dragging, bounds.width > 0 else { return nil }
            let wheel = config.wheel
            let x = (point.x-bounds.midX)*162/bounds.width
            let y = (point.y-bounds.midY)*162/bounds.height
            let radius:CGFloat = wheel.count > 11 ? 11 : 14
            guard (43...79).contains(hypot(x,y)), !(0..<wheel.count).contains(where:{ i in
                let pos = wheel.offset(at:i)
                return hypot(x-pos.width,y-pos.height) <= radius
            }) else { return nil }
            let turns = atan2(-x,y) / (2 * CGFloat.pi)
            return Int((turns+1)*CGFloat(wheel.count)) % wheel.count
        }
        override func hitTest(_ point:NSPoint) -> NSView? {
            gap(convert(point,from:superview)) == nil ? nil : self
        }
        override func mouseEntered(with event:NSEvent) { mouseMoved(with:event) }
        override func mouseMoved(with event:NSEvent) { hovered = gap(convert(event.locationInWindow,from:nil)) }
        override func mouseExited(with event:NSEvent) { hovered = nil }
        override func draw(_ dirtyRect:NSRect) {
            guard let hovered, let config, !config.dragging else { return }
            let count = config.wheel.count
            let angle = (CGFloat(hovered)+0.5)*2*CGFloat.pi/CGFloat(count)
            let scale = bounds.width/162
            let size:CGFloat = (count > 9 ? 14 : 19)*scale
            let x = bounds.midX-60.5*scale*sin(angle)
            let y = bounds.midY+60.5*scale*cos(angle)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(ovalIn:NSRect(x:x-size/2,y:y-size/2,width:size,height:size)).fill()
            let plus = NSBezierPath()
            plus.lineWidth = size/10
            plus.lineCapStyle = .round
            plus.move(to:NSPoint(x:x-size/4,y:y))
            plus.line(to:NSPoint(x:x+size/4,y:y))
            plus.move(to:NSPoint(x:x,y:y-size/4))
            plus.line(to:NSPoint(x:x,y:y+size/4))
            NSColor.white.setStroke()
            plus.stroke()
        }
        override func mouseDown(with event:NSEvent) {
            let pt = convert(event.locationInWindow,from:nil)
            guard let config, let index = gap(pt) else { return }
            hovered = index
            let profile = config.wheel.profile
            let menu = NSMenu()
            menu.addItem(withTitle:tr("Add action"),action:nil,keyEquivalent:"")
            for action in profile.unusedMenuActions {
                let item = menu.addItem(withTitle:profile.menuTitle(action),action:#selector(pick(_:)),keyEquivalent:"")
                item.target = self
                item.tag = index
                item.representedObject = action
                item.image = NSImage(systemSymbolName:profile.symbol(action),accessibilityDescription:nil)
            }
            NSMenu.popUpContextMenu(menu,with:event,for:self)
            hovered = nil
        }
        override func rightMouseDown(with event:NSEvent) { mouseDown(with:event) }
        @objc private func pick(_ sender:NSMenuItem) {
            if let action = sender.representedObject as? Action { config?.editor.insert(action,sender.tag) }
        }
    }
}

private struct RingPosition: AnimatableModifier {
    var animatableData: Double
    var start: Double?
    var end: Double
    var lane: CGFloat

    func body(content: Content) -> some View {
        // Separate the two paths halfway through a swap, returning to the ring at both ends.
        let from = start ?? end
        let progress = from == end ? 1 : (animatableData - from) / (end - from)
        let radius = 60.5 + lane * max(0, 4 * progress * (1 - progress))
        content.offset(x:-radius*sin(animatableData), y:radius*cos(animatableData))
    }
}

extension Animation {
    static let wheelEdit = Animation.easeInOut(duration:0.28)
}

struct WheelFace: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var editor: WheelItemEditor? = nil
    let wheel: WheelSelection
    var slots: (source:Int, target:Int)? = nil
    var reorder: ((Int,Int) -> Void)? = nil
    let select: (Int) -> Void
    @GestureState private var drag: WheelDrag?
    private func movement(_ i:Int) -> some SwiftUI.Gesture {
        DragGesture(minimumDistance:4,coordinateSpace:.named("wheel"))
            .updating($drag) { value,state,_ in
                state = WheelDrag(source:i,offset:value.translation,target:wheel.destination(from:i,translation:value.translation))
            }
            .onEnded { value in
                guard let target = wheel.destination(from:i,translation:value.translation), target != i else { return }
                reorder?(i,target)
            }
    }
    var body: some View {
        let diameter: CGFloat = wheel.count > 11 ? 22 : 28
        ZStack {
            Color.clear.frame(width:162,height:162).wheelGlass()
                .shadow(color:.black.opacity(0.2),radius:4,y:2)
                .allowsHitTesting(false)
            Circle().stroke(.primary.opacity(0.13),lineWidth:1).frame(width:121)
            if let editor, wheel.count < 15, !wheel.profile.unusedMenuActions.isEmpty {
                RingGaps(wheel:wheel,editor:editor,dragging:drag != nil).frame(width:162,height:162)
            }
            ForEach((0..<wheel.count).map { (index:$0, action:wheel.item(at:$0)) }, id:\.action) { slot in
                let i = slot.index
                let item = slot.action
                let position = wheel.offset(at:i)
                let target = drag?.target == i && drag?.source != i
                let selected = target || i == (drag?.source ?? wheel.index)
                let arriving = slots?.target == i
                let origin = arriving ? slots?.source : (slots?.source == i ? slots?.target : nil)
                let icon = Image(systemName:item.map(wheel.profile.symbol) ?? "xmark")
                        .font(.system(size:diameter*0.39,weight:.medium))
                        .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .frame(width:diameter,height:diameter)
                        .background {
                            if selected { Circle().fill(Color.accentColor.gradient).shadow(color:.accentColor.opacity(0.35),radius:3,y:1) }
                            else { Circle().fill(Color(nsColor:.windowBackgroundColor)).overlay(Circle().stroke(.primary.opacity(0.16))) }
                        }
                        .contentShape(Circle())
                let label = item.map(wheel.profile.menuTitle) ?? tr("Close menu")
                let preview = item.map { tr("Preview ") + wheel.profile.menuTitle($0) + tr(". Right-click to edit.") }
                let hint = editor == nil ? "" : (preview ?? tr("Preview closing the menu"))
                let mask: GestureMask = reorder != nil && item != nil ? .all : .subviews
                let layer: Double = drag?.source == i || arriving ? 2 : (origin != nil ? 1 : 0)
                let button = Button { select(i) } label: {
                    icon.opacity(drag?.source == i ? 0.35 : 1)
                        .overlay {
                            if let drag, drag.source == i {
                                icon.opacity(drag.target == nil ? 1 : 0.45)
                                    .offset(drag.offset).allowsHitTesting(false)
                            }
                        }
                }.buttonStyle(.plain).accessibilityLabel(label)
                    .buttonHint(hint)
                    .overlay {
                        if target {
                            Circle().stroke(Color.accentColor,lineWidth:2.5).padding(-4).shadow(color:.accentColor,radius:3)
                        }
                    }
                button.highPriorityGesture(movement(i),including:mask)
                    .modifier(WheelItemMenu(editor:editor,item:item,profile:wheel.profile))
                    .modifier(RingPosition(animatableData:wheel.angle(at:i),
                        start:origin.map { wheel.angle(at:$0) }, end:wheel.angle(at:i),
                        lane:arriving ? 15 : -15))
                    .transition(.offset(x:-position.width*0.25, y:-position.height*0.25)
                        .combined(with:.opacity))
                    .zIndex(layer)
            }
            VStack(spacing:3) {
                let swap = drag.flatMap { $0.target == $0.source ? nil : $0.target }.flatMap { wheel.item(at:$0) }
                Text(swap == nil ? wheel.profile.displayName : tr("Swap with"))
                    .font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                Text((swap ?? wheel.action).map(wheel.profile.menuTitle) ?? tr("Close"))
                    .font(.system(size:12,weight:.semibold))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
            }.frame(width:68).frame(width:82,height:82).background(.primary.opacity(0.06),in:Circle())
        }.frame(width:162,height:162)
            .animation(editor != nil && !reduceMotion ? .wheelEdit : nil, value:wheel.profile.items)
            .coordinateSpace(name:"wheel")
            .scaleEffect(wheel.profile.wheelScale)
            .frame(width:wheel.profile.wheelSize,height:wheel.profile.wheelSize)
    }
}

final class AppearanceDraft: ObservableObject {
    let action: Action
    let originalTitle: String
    let originalSymbol: String
    @Published var name: String
    @Published var symbol: String?
    @Published var query = ""
    @Published var showingFeedback = false
    @Published var rules: [String:FeedbackRule] = [:]
    init(_ action:Action,profile:Profile) {
        self.action = action
        let shortcut = profile.shortcut(action)
        originalTitle = shortcut?.label ?? profile.title(action)
        originalSymbol = action.symbol
        let custom = profile.menuAppearance?[action.rawValue]
        name = shortcut?.customName ?? custom?.name ?? ""
        symbol = shortcut?.validSymbol ?? custom?.symbol
        if shortcut != nil { rules[action.rawValue] = profile.feedback?[action.rawValue] }
    }
    func reset() {
        name = ""
        symbol = nil
        query = ""
    }
    func apply(to profile:inout Profile) {
        let trimmed = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let displayName = trimmed.isEmpty || trimmed == originalTitle ? nil : trimmed
        let chosen = symbol == originalSymbol ? nil : symbol
        if let index = profile.shortcuts?.firstIndex(where:{ $0.action == action }) {
            var feedback = profile.feedback ?? [:]
            feedback[action.rawValue] = rules[action.rawValue]
            profile.feedback = feedback.isEmpty ? nil : feedback
            profile.shortcuts?[index].customName = displayName
            profile.shortcuts?[index].symbolName = chosen
        } else if Action.allCases.contains(action) {
            var icons = profile.menuAppearance ?? [:]
            icons[action.rawValue] = displayName == nil && chosen == nil ? nil : MenuAppearance(name:displayName,symbol:chosen)
            profile.menuAppearance = icons.isEmpty ? nil : icons
        }
    }
    static let baseSymbols = """
    keyboard laptopcomputer ipad iphone desktopcomputer display macbook.and.iphone ipad.landscape
    iphone.landscape iphone.gen3 phone phone.fill phone.circle phone.down applewatch
    table.furniture table.furniture.fill tablecells tablecells.fill chair deskclock bed.double sofa lamp.desk
    macmini macstudio macpro.gen3 macwindow.on.rectangle tv tv.and.hifispeaker appletv
    airpods airpodspro airpodsmax beats.headphones hifispeaker homepod magicmouse computermouse
    keyboard.fill keyboard.badge.ellipsis gamecontroller dpad joystick radio dot.radiowaves.left.and.right
    externaldrive internaldrive opticaldisc sdcard usb.flashdrive cable.connector cpu memorychip server.rack
    scanner webcam airport.extreme wifi.slash antenna.radiowaves.left.and.right network bluetooth
    command option shift control return delete.left escape spacebar
    arrow.uturn.backward arrow.uturn.forward arrow.left arrow.right arrow.up arrow.down
    plus minus plus.magnifyingglass minus.magnifyingglass magnifyingglass viewfinder
    arrow.up.left.and.arrow.down.right arrow.down.right.and.arrow.up.left
    cursorarrow hand.draw hand.raised hand.tap lasso selection.pin.in.out
    pencil pencil.tip highlighter eraser paintbrush paintpalette eyedropper crop
    scissors doc.on.doc clipboard doc.badge.plus square.and.arrow.down square.and.arrow.up
    folder folder.badge.plus tray printer trash archivebox bookmark tag flag
    square.on.square square.stack.3d.up rectangle.split.2x1 square.grid.2x2
    rectangle.on.rectangle macwindow sidebar.left desktopcomputer display
    textformat text.cursor bold italic underline strikethrough text.alignleft list.bullet
    play.fill pause.fill stop.fill record.circle forward.fill backward.fill
    music.note headphones speaker.wave.3 speaker.slash mic mic.slash video camera photo
    star.fill heart.fill bolt.fill sparkles wand.and.stars sun.max moon.fill
    eye eye.slash lock lock.open gearshape slider.horizontal.3 checkmark xmark
    terminal chevron.left.forwardslash.chevron.right globe link envelope calendar clock
    bell person bubble.left paperplane house wifi power lightbulb
    playpause forward.end backward.end goforward.10 gobackward.10 shuffle repeat repeat.1
    play.circle pause.circle stop.circle record.circle waveform waveform.circle metronome tuningfork
    speaker speaker.wave.1 speaker.wave.2 speaker.zzz music.mic music.quarternote guitars piano music.note.list
    film film.stack photo.stack photo.on.rectangle camera.viewfinder camera.rotate video.slash flashlight.on.fill
    arrow.clockwise arrow.counterclockwise arrow.left.and.right arrow.up.and.down arrow.triangle.2.circlepath
    arrow.up.left arrow.up.right arrow.down.left arrow.down.right arrow.turn.down.left arrow.swap
    chevron.left chevron.right chevron.up chevron.down chevron.backward.2 chevron.forward.2
    rectangle.expand.vertical rectangle.compress.vertical rectangle.split.1x2 rectangle.grid.2x2
    sidebar.right menubar.rectangle dock.rectangle rectangle.stack window.shade.open pip pip.enter pip.exit
    square.grid.3x3 square.grid.4x3.fill grid circle.grid.2x2 circle.grid.3x3 uiwindow.split.2x1
    doc doc.text doc.plaintext doc.richtext doc.badge.gearshape doc.append doc.on.clipboard
    folder.circle folder.fill.badge.plus folder.badge.gearshape tray.and.arrow.down tray.and.arrow.up
    externaldrive.badge.plus books.vertical book book.closed newspaper note note.text list.number
    list.dash list.star checklist text.aligncenter text.alignright text.justify text.badge.plus
    character.cursor.ibeam paragraphsign quote.opening quote.closing bold.italic textformat.size textformat.abc
    paintbrush.pointed pencil.circle pencil.and.outline scribble ruler pencil.and.ruler rotate.left rotate.right
    rotate.3d move.3d scale.3d cube cube.transparent cylinder triangle diamond hexagon octagon
    square circle oval capsule seal shield drop flame leaf snowflake cloud cloud.rain cloud.sun
    sun.min sun.max.fill sunrise sunset moon.stars light.max light.min lightbulb.max power.circle
    battery.100percent battery.50percent battery.25percent bolt.batteryblock battery.100percent.bolt
    hourglass timer stopwatch alarm clock.arrow.circlepath calendar.badge.plus calendar.badge.clock
    globe.americas globe.europe.africa map location location.circle compass mappin mappin.and.ellipse
    car bus bicycle airplane tram train.side.front.car ferry figure.walk figure.run figure.hiking
    person.2 person.3 person.crop.circle person.badge.plus facetime message ellipsis.bubble bubble.right
    at envelope.open mail.stack bell.slash bell.badge megaphone microphone badge.plus
    cart bag creditcard wallet.pass gift shippingbox briefcase suitcase wrench hammer wrench.and.screwdriver
    gear gearshape.2 slider.vertical.3 dial.low dial.medium dial.high speedometer switch.2
    key key.fill lock.shield touchid faceid fingerprint qrcode barcode icloud icloud.and.arrow.up
    icloud.and.arrow.down safari compass.fill terminal.fill apple.logo app app.badge puzzlepiece.extension
    info.circle questionmark.circle exclamationmark.triangle xmark.circle checkmark.circle plus.circle minus.circle
    star sparkles.rectangle.stack heart hand.thumbsup hand.thumbsdown hand.point.up hand.wave hand.pinch
    cup.and.saucer mug fork.knife birthday.cake pawprint dog cat fish bird tree mountain.2
    """.split(whereSeparator:{ $0.isWhitespace }).map(String.init)
    static let symbols: [String] = {
        var seen = Set<String>()
        return (baseSymbols + baseSymbols.map { $0 + ".fill" } + baseSymbols.map { $0 + ".circle" }).filter {
            seen.insert($0).inserted &&
                NSImage(systemSymbolName:$0,accessibilityDescription:nil) != nil
        }
    }()
    static let aliases = ["laptopcomputer":"macbook notebook ноутбук макбук","ipad":"tablet планшет","iphone":"smartphone смартфон телефон","phone":"телефон","table.furniture":"desk стол","desktopcomputer":"computer компьютер","display":"монитор экран","keyboard":"клавиатура","computermouse":"мышь","headphones":"наушники","speaker":"звук громкость","music":"музыка","camera":"камера"]
    var matches: [String] {
        let q = query.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else { return Self.symbols }
        var matches = Self.symbols.filter { name in
            name.contains(q) || Self.aliases.contains { name.hasPrefix($0.key) && $0.value.contains(q) }
        }
        if NSImage(systemSymbolName:q,accessibilityDescription:nil) != nil {
            matches.removeAll { $0 == q }
            matches.insert(q,at:0)
        }
        return matches
    }
}
