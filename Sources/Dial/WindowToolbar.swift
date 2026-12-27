import SwiftUI
import Combine

private extension NSToolbarItem.Identifier {
    static let profiles = Self("Dial.Profiles")
    static let preferences = Self("Dial.Settings")
}

struct ConnectionStatus: View {
    @ObservedObject var model: Controller
    private var connected: Bool { model.status == "Connected" }
    private var waiting: Bool { model.status.hasPrefix("Waiting") }

    private var explanation: String {
        switch model.status {
        case "Connected":
            return model.enabled
                ? tr("Surface Dial is connected. Turns and presses use the active app’s profile.")
                : tr("Surface Dial is connected, but controls are paused. Turn on Enable Dial in Settings → Setup.")
        case "Input access denied":
            return tr("macOS blocked Dial input. Open Settings → Setup → Input Monitoring, allow Dial, then reopen the app.")
        case "Dial unavailable":
            return tr("Dial was detected but could not be opened. Check the Bluetooth connection and close other apps that use the Dial.")
        default:
            return tr("Turn or press Surface Dial to wake it. If it doesn’t connect, check the batteries and Bluetooth pairing in Settings → Setup.")
        }
    }

    var body: some View {
        HStack(spacing:6) {
            Image(systemName:connected ? "checkmark.circle.fill" : waiting ? "antenna.radiowaves.left.and.right" : "exclamationmark.triangle.fill")
                .foregroundStyle(connected ? Color.green : waiting ? Color.secondary : Color.orange)
            Text(tr(model.status)).font(.callout).lineLimit(1)
        }.fixedSize().padding(.horizontal,9).frame(height:36)
            .background {
                if #available(macOS 26, *) {
                    Capsule().fill(.clear).glassEffect(.regular,in:Capsule())
                } else {
                    Capsule().fill(.regularMaterial)
                }
            }
            .overlay(HoverHint(trigger:.info,text:explanation))
            .allowsHitTesting(false)
            .accessibilityHint(explanation)
            .accessibilityElement(children:.combine)
    }
}

private struct SidebarButtonStyle: ButtonStyle {
    @StateObject private var hover = IconHighlight()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .foregroundStyle(hover.active ? Color.primary : Color.primary.opacity(0.85))
            .background(Color.primary.opacity(configuration.isPressed ? 0.22 : hover.active ? 0.13 : 0),in:Circle())
            .background {
                if #available(macOS 26, *) {
                    Circle().fill(.clear).glassEffect(.regular,in:Circle())
                } else {
                    Circle().fill(.regularMaterial)
                }
            }
            .onHover { hover.active = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration:0.1),value:hover.active)
    }
}

private struct SidebarControls: View {
    @ObservedObject var model: Controller

    private func control(_ title:String, _ symbol:String, action:@escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:16,weight:.medium))
                .frame(width:36,height:36).contentShape(Circle())
        }
        .buttonStyle(SidebarButtonStyle())
        .accessibilityLabel(title).buttonHint(symbol == "plus" ? tr("Add an application profile") : title)
    }

    var body: some View {
        HStack(spacing:8) {
            control(tr("Add application"),"plus",action:model.add)
                .opacity(model.sidebarVisible ? 1 : 0)
                .animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeInOut(duration:SidebarToolbarView.duration),value:model.sidebarVisible)
                .allowsHitTesting(model.sidebarVisible)
                .accessibilityHidden(!model.sidebarVisible)
            control(model.sidebarVisible ? tr("Hide sidebar") : tr("Show sidebar"),"sidebar.left") {
                model.sidebarVisible.toggle()
            }
        }
        .padding(5)
    }
}

// Move the entire hosting view so the glass and SF Symbols share one transform.
private final class SidebarToolbarView: NSView {
    static let duration: TimeInterval = 0.25
    private var visibility: AnyCancellable?

    init(model:Controller) {
        super.init(frame:NSRect(x:0,y:0,width:108,height:38))
        wantsLayer = true
        clipsToBounds = false
        let host = NSHostingView(rootView:SidebarControls(model:model))
        host.wantsLayer = true
        // Leave room for the glass rim even when AppKit compresses the toolbar item.
        host.frame = NSRect(x:model.sidebarVisible ? 23 : -49,y:bounds.midY - 23,width:90,height:46)
        host.autoresizingMask = [.minYMargin,.maxYMargin]
        addSubview(host)
        visibility = model.$sidebarVisible.removeDuplicates().dropFirst().sink { [weak host] visible in
            guard let host else { return }
            let origin = NSPoint(x:visible ? 23 : -49,y:host.frame.minY)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                host.setFrameOrigin(origin)
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = Self.duration
                    context.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
                    host.animator().setFrameOrigin(origin)
                }
            }
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width:108,height:38) }
    required init?(coder:NSCoder) { fatalError() }
}

extension Controller: NSWindowDelegate {
    func windowWillResize(_ sender:NSWindow, to size:NSSize) -> NSSize {
        let minimum = Preferences.minimumSize
        return NSSize(width:max(size.width,minimum.width), height:max(size.height,minimum.height))
    }
}

extension Controller: NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        [.profiles,.flexibleSpace,.preferences]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag:Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier:id)
        switch id {
        case .profiles:
            item.label = tr("Profiles")
            item.visibilityPriority = .high
            item.isBordered = false
            if #available(macOS 26, *) { item.isNavigational = true; item.isBordered = false }
            item.view = SidebarToolbarView(model:self)
        case .preferences:
            item.label = tr("Settings")
            item.isBordered = false
            let settings = Button { [weak self] in self?.selected = nil } label: {
                Image(systemName:"gearshape").font(.system(size:17,weight:.medium))
                    .frame(width:36,height:36).contentShape(Circle())
            }
            .buttonStyle(SidebarButtonStyle())
            .accessibilityLabel(tr("Settings")).buttonHint(tr("Open Dial settings"))
            let host = NSHostingView(rootView:settings)
            host.frame.size = host.fittingSize
            item.view = host
        default:
            return nil
        }
        return item
    }


}

// Keep the native toolbar and its drag region intact. Only tint the detail column.
final class PreferencesWindow: NSWindow {
    weak var model: Controller?
    private var headerArea: NSTrackingArea?

    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        guard let view = contentView else { return }
        let rect = view.convert(headerRect,from:nil)
        guard headerArea?.rect != rect else { return }
        if let headerArea { view.removeTrackingArea(headerArea) }
        let area = NSTrackingArea(rect:rect,options:[.activeInKeyWindow,.mouseEnteredAndExited],owner:self)
        headerArea = area
        view.addTrackingArea(area)
    }

    private var headerRect: NSRect {
        let top = contentLayoutRect.maxY
        return NSRect(x:0,y:top,width:frame.width,height:max(0,frame.height-top))
    }

    private func highlight(_ active:Bool) {
        let height = active ? headerRect.height : 0
        if model?.headerHighlight != height { model?.headerHighlight = height }
    }

    override func sendEvent(_ event:NSEvent) {
        if event.type == .mouseMoved || event.type == .scrollWheel {
            highlight(isKeyWindow && headerRect.contains(event.locationInWindow))
        }
        super.sendEvent(event)
    }

    override func mouseEntered(with event:NSEvent) {
        if event.trackingArea === headerArea { highlight(true) }
        else { super.mouseEntered(with:event) }
    }
    override func mouseExited(with event:NSEvent) {
        if event.trackingArea === headerArea { highlight(false) }
        else { super.mouseExited(with:event) }
    }
    override func resignKey() {
        highlight(false)
        super.resignKey()
    }
}
