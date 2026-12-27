// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Dial", defaultLocalization: "en", platforms: [.macOS(.v14)], targets: [.executableTarget(name: "Dial", resources: [.process("Resources")])])
