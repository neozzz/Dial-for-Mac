import SwiftUI

struct GitHubRelease: Decodable {
    let tag_name: String
    let draft: Bool
    let prerelease: Bool

    // Dial publishes numeric tags such as v0.1.0. Never follow URLs supplied in release metadata.
    static func components(_ value: String) -> [Int]? {
        guard value.utf8.count < 64 else { return nil }
        let parts = value.dropFirst(value.hasPrefix("v") ? 1 : 0).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        return numbers.count == 3 ? numbers : nil
    }

    static func version(from data: Data) -> String? {
        guard let release = try? JSONDecoder().decode(Self.self, from: data),
              !release.draft, !release.prerelease, components(release.tag_name) != nil else { return nil }
        return release.tag_name
    }

    static func newer(_ tag: String, than local: String) -> Bool {
        guard let remote = components(tag), let installed = components(local) else { return false }
        return installed.lexicographicallyPrecedes(remote)
    }
}

final class UpdateChecker: ObservableObject {
    static let endpoint = URL(string:"https://api.github.com/repos/neozzz/Dial-for-Mac/releases/latest")!
    private let defaults: UserDefaults
    private let session: URLSession
    private var timer: Timer?
    private var manualResult: (() -> Void)?
    var beforeRestart: (() -> Void)?
    var resumeInput: (() -> Void)?
    @Published private(set) var phase: String?
    var installing: Bool { phase != nil }
    let installed: String
    @Published private(set) var checking = false
    @Published private(set) var failed = false
    @Published private(set) var latest: String?
    @Published private(set) var lastCheck: Date?
    @Published var automatic: Bool {
        didSet {
            guard automatic != oldValue else { return }
            defaults.set(automatic, forKey:"automaticUpdateChecks")
            schedule()
        }
    }

    init(defaults: UserDefaults = .standard, session: URLSession = URLSession(configuration:.ephemeral),
         installed: String = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "") {
        self.defaults = defaults
        self.session = session
        self.installed = installed
        automatic = defaults.bool(forKey:"automaticUpdateChecks")
        lastCheck = defaults.object(forKey:"lastReleaseCheck") as? Date
        latest = defaults.string(forKey:"lastReleaseTag").flatMap { GitHubRelease.components($0) == nil ? nil : $0 }
    }

    deinit { timer?.invalidate() }

    var available: String? {
        guard !failed, !checking, let latest, GitHubRelease.newer(latest, than:installed) else { return nil }
        return latest
    }

    var message: String {
        if let phase { return tr(phase) }
        if checking { return tr("Checking for updates…") }
        if failed { return tr("Could not check GitHub for updates. Try again later.") }
        if let available { return tr("Dial %@ is available.", available) }
        if latest != nil { return tr("Dial %@ is up to date.", installed) }
        return tr("Installed version: %@", installed)
    }

    func prompt() {
        guard !checking, !installing else { return }
        let alert = NSAlert()
        let tag = available
        alert.messageText = tag.map { tr("Dial %@ is available.", $0) } ?? message
        if tag != nil {
            alert.informativeText = tr("Dial will download and verify the update, then restart. Your profiles and settings will be kept.")
            alert.addButton(withTitle:tr("Install and Restart"))
            alert.addButton(withTitle:tr("Cancel")).keyEquivalent = "\u{1b}"
        }
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn, let tag, tag == available, !installing else { return }
        phase = "Downloading update…"
        timer?.invalidate()
        Task { @MainActor in
            do {
                let installer = try UpdateInstaller(tag:tag,installed:installed)
                let (data, signature) = try await installer.download(session:session)
                phase = "Verifying update…"
                let staged = try await Task.detached {
                    try installer.stage(data,signature:signature)
                }.value
                phase = "Restarting Dial…"
                beforeRestart?()
                try await UpdateInstaller.replace(installer.target,with:staged) {
                    try await UpdateInstaller.relaunch(installer.target)
                }
                NSApp.terminate(nil)
            } catch {
                if phase == "Restarting Dial…" { resumeInput?() }
                let step = phase
                phase = nil
                let failure = NSAlert()
                failure.messageText = tr("Update failed")
                switch error {
                case InstallError.location:
                    failure.informativeText = tr("Dial needs a writable location. Move it to Applications and try again.")
                case InstallError.launch:
                    failure.informativeText = tr("The new version could not start. The previous version was restored.")
                case InstallError.recovery(let url):
                    failure.informativeText = tr("The previous version could not be restored. Backup: %@",url.path)
                default:
                    failure.informativeText = step == "Downloading update…"
                        ? tr("Could not download the update and its signature. Try again later.")
                        : tr("The update could not be verified. Your app was not replaced.")
                }
                NSApp.activate(ignoringOtherApps:true)
                failure.runModal()
                schedule()
            }
        }
    }

    func schedule() {
        timer?.invalidate()
        timer = nil
        guard automatic, !checking, !installing else { return }
        let delay = latest == nil ? 0 : Self.delay(since:lastCheck, now:Date())
        if delay == 0 { check() }
        else { schedule(after:delay) }
    }

    static func delay(since last: Date?, now: Date) -> TimeInterval {
        guard let last, last <= now else { return 0 }
        return max(0, 86400 - now.timeIntervalSince(last))
    }

    private func schedule(after delay: TimeInterval) {
        timer = Timer.scheduledTimer(withTimeInterval:delay, repeats:false) { [weak self] _ in
            guard let self, self.automatic else { return }
            self.check()
        }
    }

    func check(completion: (() -> Void)? = nil) {
        guard !installing else { return }
        if let completion { manualResult = completion }
        guard !checking else { return }
        timer?.invalidate()
        checking = true
        failed = false
        var request = URLRequest(url:Self.endpoint, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField:"Accept")
        request.setValue("Dial-for-Mac", forHTTPHeaderField:"User-Agent")
        session.dataTask(with:request) { [weak self] data, response, error in
            let success = error == nil && response?.url?.scheme == "https" && (response as? HTTPURLResponse)?.statusCode == 200
            let tag = success ? data.flatMap(GitHubRelease.version) : nil
            DispatchQueue.main.async { [weak self] in self?.finish(tag) }
        }.resume()
    }

    private func finish(_ tag: String?) {
        checking = false
        if let tag, GitHubRelease.components(installed) != nil {
            latest = tag
            lastCheck = Date()
            defaults.set(tag, forKey:"lastReleaseTag")
            defaults.set(lastCheck, forKey:"lastReleaseCheck")
        } else {
            failed = true
            // A withdrawn release must not remain installable from the cached tag.
            latest = nil
            defaults.removeObject(forKey:"lastReleaseTag")
        }
        if automatic { schedule(after:failed ? 3600 : 86400) }
        let completion = manualResult
        manualResult = nil
        completion?()
    }
}

struct UpdateSettings: View {
    @ObservedObject var updates: UpdateChecker
    var body: some View {
        LabeledContent(tr("Check for updates automatically")) {
            Toggle(tr("Check for updates automatically"), isOn:$updates.automatic)
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
                .buttonHint(tr("Check GitHub Releases daily. Nothing is installed automatically."))
        }
        HStack {
            VStack(alignment:.leading, spacing:3) {
                Text(updates.message).fixedSize(horizontal:false, vertical:true)
                if let date = updates.lastCheck {
                    Text(tr("Last checked: %@", date.formatted(date:.abbreviated,time:.shortened)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if updates.checking || updates.installing {
                ProgressView().controlSize(.small)
            } else if updates.available != nil {
                Button(tr("Install Update…")) { updates.prompt() }
                    .buttonHint(tr("Download, verify and restart Dial after confirmation."))
            } else {
                Button(tr("Check now")) { updates.check() }
                    .buttonHint(tr("Check GitHub for a newer version of Dial."))
            }
        }
    }
}

extension Controller {
    @objc func checkForUpdates() {
        updates.check { [weak self] in self?.updates.prompt() }
    }

    @objc func openUpdate() { updates.prompt() }
}
