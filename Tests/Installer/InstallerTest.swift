import Foundation
import CryptoKit

final class AssetProtocol: URLProtocol {
    static var assets = [URL:Data]()
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        let asset = Self.assets[url]
        let response = HTTPURLResponse(url:url,statusCode:asset == nil ? 404 : 200,httpVersion:nil,headerFields:nil)!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        if let asset { client?.urlProtocol(self,didLoad:asset) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main
struct InstallerTest {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
        let target = root.appendingPathComponent("Dial.app")
        let marker = root.appendingPathComponent("started")
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:root.appendingPathComponent("test.key")))
        try key.publicKey.rawRepresentation.base64EncodedString().write(to:target.appendingPathComponent("Contents/Resources/UpdatePublicKey.txt"),atomically:true,encoding:.utf8)
        let installer = try UpdateInstaller(tag:"v1.2.3",installed:"1.2.2",target:target)
        precondition(installer.archive.lastPathComponent == "Dial-1.2.3-macOS-universal.zip")
        let data = try Data(contentsOf:root.appendingPathComponent("fixture.zip"))
        let signature = try key.signature(for:data)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AssetProtocol.self]
        let session = URLSession(configuration:config)
        do {
            _ = try await installer.download(session:session)
            fatalError("accepted unsigned release")
        } catch InstallError.download {}
        AssetProtocol.assets = [installer.archive:data, installer.archive.appendingPathExtension("sig"):signature]
        let (downloaded, received) = try await installer.download(session:session)
        precondition(downloaded == data && received == signature)
        print("Signed asset download and missing signature handling passed")
        do {
            _ = try installer.stage(data + Data([1]),signature:signature)
            fatalError("accepted tampered data")
        } catch InstallError.signature {}
        do {
            _ = try UpdateInstaller(tag:"v1.2.4",installed:"1.2.2",target:target).stage(data,signature:signature)
            fatalError("accepted wrong version")
        } catch InstallError.invalidBundle {}
        let incomplete = try Data(contentsOf:root.appendingPathComponent("missing-key.zip"))
        do {
            _ = try installer.stage(incomplete,signature:key.signature(for:incomplete))
            fatalError("accepted a build that cannot verify its next update")
        } catch InstallError.invalidBundle {}
        let previous = target.appendingPathComponent("old")
        let staged = try installer.stage(data,signature:signature)
        do {
            try await UpdateInstaller.replace(target,with:staged) {
                precondition(!FileManager.default.fileExists(atPath:previous.path))
                throw InstallError.launch
            }
            fatalError("expected failed launch")
        } catch InstallError.launch {}
        precondition(FileManager.default.fileExists(atPath:previous.path))
        if CommandLine.arguments.contains("--launch") {
            let flag = root.appendingPathComponent("exitEarly")
            try Data().write(to:flag)
            let broken = try installer.stage(data,signature:signature)
            do {
                try await UpdateInstaller.replace(target,with:broken) {
                    try await UpdateInstaller.relaunch(target)
                }
                fatalError("startup failure did not trigger rollback")
            } catch InstallError.launch {}
            precondition(FileManager.default.fileExists(atPath:previous.path))
            try FileManager.default.removeItem(at:marker)
            try FileManager.default.removeItem(at:flag)
            print("Early process exit restored the previous app")
        }
        let replacement = try installer.stage(data,signature:signature)
        try await UpdateInstaller.replace(target,with:replacement) {
            if CommandLine.arguments.contains("--launch") {
                try await UpdateInstaller.relaunch(target)
            }
        }
        precondition(!FileManager.default.fileExists(atPath:previous.path))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath:root.path)
        precondition(!leftovers.contains { $0.hasPrefix(".Dial-update-") })
        if CommandLine.arguments.contains("--launch") {
            for _ in 0..<50 {
                if FileManager.default.fileExists(atPath:marker.path) { break }
                try await Task.sleep(nanoseconds:100_000_000)
            }
            precondition(FileManager.default.fileExists(atPath:marker.path))
            print("Replacement app launched at the original path")
        }
        print("Signature, version, atomic swap and rollback passed")
    }
}
