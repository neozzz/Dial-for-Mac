import SwiftUI

struct GitHubRelease: Decodable {
    let tag_name: String
    let draft: Bool
    let prerelease: Bool

    // Dial publishes numeric tags such as v0.1.0. Never follow URLs supplied in release metadata.
    static func components(_ value: String) -> [Int]? {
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
        guard let latest, GitHubRelease.newer(latest, than:installed) else { return nil }
        return latest
    }

    var message: String {
        if checking { return tr("Checking for updates…") }
        if failed { return tr("Could not check GitHub for updates. Try again later.") }
        if let available { return tr("Dial %@ is available.", available) }
        if latest != nil { return tr("Dial %@ is up to date.", installed) }
        return tr("Installed version: %@", installed)
    }

    func openRelease() {
        guard let available, let url = URL(string:"https://github.com/neozzz/Dial-for-Mac/releases/tag/" + available) else { return }
        NSWorkspace.shared.open(url)
    }

    func schedule() {
        timer?.invalidate()
        timer = nil
        guard automatic, !checking else { return }
        let delay = Self.delay(since:lastCheck, now:Date())
        if delay == 0 { check() }
        else { schedule(after:delay) }
    }

    static func delay(since last: Date?, now: Date) -> TimeInterval {
        guard let last, last <= now else { return 0 }
        return max(0, 86400 - now.timeIntervalSince(last))
    }

    private func schedule(after delay: TimeInterval) {
        timer = Timer.scheduledTimer(withTimeInterval:delay, repeats:false) { [weak self] _ in
            self?.schedule()
        }
    }

    func check(completion: (() -> Void)? = nil) {
        if let completion { manualResult = completion }
        guard !checking else { return }
        timer?.invalidate()
        checking = true
        failed = false
        var request = URLRequest(url:Self.endpoint, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField:"Accept")
        request.setValue("Dial-for-Mac", forHTTPHeaderField:"User-Agent")
        session.dataTask(with:request) { [weak self] data, response, error in
            let success = error == nil && (response as? HTTPURLResponse)?.statusCode == 200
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
        } else { failed = true }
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
            if updates.checking {
                ProgressView().controlSize(.small)
            } else if updates.available != nil && !updates.failed {
                Button(tr("View on GitHub")) { updates.openRelease() }
                    .buttonHint(tr("Open the release page in your browser."))
            } else {
                Button(tr("Check now")) { updates.check() }
                    .buttonHint(tr("Check GitHub for a newer version of Dial."))
            }
        }
    }
}

extension Controller {
    @objc func checkForUpdates() {
        updates.check { [weak self] in
            guard let self else { return }
            let alert = NSAlert()
            alert.messageText = self.updates.message
            let available = !self.updates.failed && self.updates.available != nil
            if available {
                alert.informativeText = tr("Installed version: %@", self.updates.installed)
                alert.addButton(withTitle:tr("View on GitHub"))
                alert.addButton(withTitle:tr("Cancel"))
            }
            NSApp.activate(ignoringOtherApps:true)
            if alert.runModal() == .alertFirstButtonReturn && available { self.updates.openRelease() }
        }
    }

    @objc func openUpdate() { updates.openRelease() }
}
