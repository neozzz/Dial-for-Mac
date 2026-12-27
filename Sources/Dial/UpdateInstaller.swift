import AppKit
import CryptoKit

enum InstallError: Error {
    case download, signature, invalidBundle, location, launch, recovery(URL)
}

// Only extract archives signed by the release maintainer. A checksum from the same
// download site alone would not protect users if the release assets were replaced.
struct UpdateInstaller {
    let target: URL
    let version: String
    let archive: URL
    let key: Data

    init(tag: String, installed: String, target: URL = Bundle.main.bundleURL) throws {
        guard GitHubRelease.newer(tag, than:installed) else { throw InstallError.invalidBundle }
        self.target = target
        version = String(tag.dropFirst(tag.hasPrefix("v") ? 1 : 0))
        guard let url = URL(string:"https://github.com/neozzz/Dial-for-Mac/releases/download/\(tag)/Dial-\(version)-macOS-universal.zip"),
              let publicKey = Self.publicKey(in:target) else { throw InstallError.signature }
        archive = url
        key = publicKey
    }

    private static func publicKey(in app: URL) -> Data? {
        let file = app.appendingPathComponent("Contents/Resources/UpdatePublicKey.txt")
        guard let text = try? String(contentsOf:file,encoding:.utf8),
              let data = Data(base64Encoded:text.trimmingCharacters(in:.whitespacesAndNewlines)),
              data.count == 32 else { return nil }
        return data
    }

    private func fetch(_ url: URL, limit: Int, session: URLSession) async throws -> Data {
        var request = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:60)
        request.setValue("Dial-for-Mac",forHTTPHeaderField:"User-Agent")
        let (bytes,response) = try await session.bytes(for:request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.expectedContentLength <= limit else { throw InstallError.download }
        var result = Data()
        if response.expectedContentLength > 0 { result.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in bytes {
            guard result.count < limit else { throw InstallError.download }
            result.append(byte)
        }
        return result
    }

    func download(session: URLSession) async throws -> (Data, Data) {
        let signature = try await fetch(archive.appendingPathExtension("sig"),limit:64,session:session)
        guard signature.count == 64 else { throw InstallError.signature }
        return (try await fetch(archive,limit:64*1024*1024,session:session),signature)
    }

    private func run(_ tool:String, _ args:[String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath:tool)
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw InstallError.invalidBundle }
    }

    func stage(_ data:Data, signature:Data) throws -> URL {
        let verifier = try Curve25519.Signing.PublicKey(rawRepresentation:key)
        guard verifier.isValidSignature(signature,for:data) else { throw InstallError.signature }
        let fm = FileManager.default
        let parent = target.deletingLastPathComponent()
        guard target.pathExtension == "app", fm.isWritableFile(atPath:parent.path),
              try target.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true
        else { throw InstallError.location }
        let folder = parent.appendingPathComponent(".Dial-update-" + UUID().uuidString)
        do { try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700]) }
        catch { throw InstallError.location }
        do {
            let zip = folder.appendingPathComponent("update.zip")
            try data.write(to:zip)
            try run("/usr/bin/ditto",["-x","-k",zip.path,folder.path])
            let app = folder.appendingPathComponent("Dial.app")
            let info = try Data(contentsOf:app.appendingPathComponent("Contents/Info.plist"))
            let plist = try PropertyListSerialization.propertyList(from:info,format:nil) as? [String:Any]
            guard plist?["CFBundleIdentifier"] as? String == "io.github.neozzz.Dial",
                  plist?["CFBundlePackageType"] as? String == "APPL",
                  plist?["CFBundleShortVersionString"] as? String == version,
                  plist?["CFBundleExecutable"] as? String == "Dial",
                  Self.publicKey(in:app) == key,
                  fm.isExecutableFile(atPath:app.appendingPathComponent("Contents/MacOS/Dial").path),
                  try app.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true
            else { throw InstallError.invalidBundle }
            try run("/usr/bin/codesign",["--verify","--strict","--all-architectures",app.path])
            try fm.removeItem(at:zip)
            return app
        } catch {
            try? fm.removeItem(at:folder)
            throw error
        }
    }

    // Both bundles are on the same volume. Keep the old bundle until Launch Services
    // has opened the replacement. Never delete the backup if rollback itself fails.
    static func replace(_ target:URL, with staged:URL, launch:() async throws -> Void) async throws {
        let folder = staged.deletingLastPathComponent()
        guard renamex_np(target.path,staged.path,UInt32(RENAME_SWAP)) == 0 else {
            try? FileManager.default.removeItem(at:folder)
            throw InstallError.location
        }
        do { try await launch() }
        catch {
            guard renamex_np(target.path,staged.path,UInt32(RENAME_SWAP)) == 0 else {
                throw InstallError.recovery(staged)
            }
            try? FileManager.default.removeItem(at:folder)
            throw InstallError.launch
        }
        try? FileManager.default.removeItem(at:folder)
    }

    @MainActor static func relaunch(_ url:URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        let replacement = try await NSWorkspace.shared.openApplication(at:url,configuration:configuration)
        guard replacement.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              replacement.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path,
              !replacement.isTerminated else { throw InstallError.launch }
        // Launch Services can report success before a startup failure. Keep the
        // original bundle around briefly while the new process starts its run loop.
        try? await Task.sleep(nanoseconds:1_000_000_000)
        guard !replacement.isTerminated else { throw InstallError.launch }
    }
}
