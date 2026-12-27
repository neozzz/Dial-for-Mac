import ServiceManagement
import SwiftUI

protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

final class LoginItemState: NSObject, ObservableObject {
    private let service: LoginService

    init(service: LoginService = SMAppService.mainApp) {
        self.service = service
    }

    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private(set) var error: String?
    var enabled: Bool { status == .enabled }

    func refresh() {
        let current = service.status
        guard status != current else { return }
        error = nil
        status = current
    }

    func setEnabled(_ requested: Bool) {
        error = nil
        refresh()
        guard requested != enabled, status != .requiresApproval else { return }
        do {
            if requested { try service.register() }
            else { try service.unregister() }
            refresh()
            if requested && status == .notFound {
                error = tr("Move Dial to Applications and reopen it to set up automatic launch.")
            }
        } catch {
            refresh()
            if enabled != requested && status != .requiresApproval {
                self.error = error.localizedDescription
            }
        }
    }

    func request(_ value: Bool) {
        setEnabled(value)
        if value && status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    func menuItem() -> NSMenuItem {
        refresh()
        let entry = NSMenuItem(title: tr("Launch at login"), action: #selector(toggleLogin(_:)), keyEquivalent: "")
        entry.target = self
        entry.state = enabled ? .on : .off
        entry.toolTip = tr("Start Dial in the menu bar when you sign in to your Mac.")
        return entry
    }

    @objc func toggleLogin(_ sender: NSMenuItem) {
        request(sender.state != .on)
        sender.state = enabled ? .on : .off
        if let error {
            let alert = NSAlert()
            alert.messageText = tr("Launch at login")
            alert.informativeText = error
            alert.runModal()
        }
    }
}

struct LoginItemRow: View {
    @ObservedObject var item: LoginItemState

    var body: some View {
        LabeledContent(tr("Launch at login")) {
            Toggle(tr("Launch at login"), isOn: Binding(
                get: { item.enabled },
                set: item.request
            ))
            .toggleStyle(.switch).controlSize(.small).labelsHidden()
            .buttonHint(tr("Start Dial in the menu bar when you sign in to your Mac."))
        }
        .onAppear { item.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            item.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            item.refresh()
        }

        if item.status == .requiresApproval || item.error != nil {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.error ?? tr("Allow Dial in Login Items to start it automatically."))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(tr("Open Login Items")) { SMAppService.openSystemSettingsLoginItems() }
                    .buttonStyle(.link)
                    .buttonHint(tr("Open Login Items in System Settings."))
            }
        }
    }
}
