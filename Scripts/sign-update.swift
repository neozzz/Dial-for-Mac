import Foundation
import CryptoKit

// Run from the repository root. Never store the private key in a checkout or release asset.
let fm = FileManager.default
let directory = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Dial Release Signing")
let file = directory.appendingPathComponent("ed25519.key")
let publicFile = URL(fileURLWithPath:"UpdatePublicKey.txt")
let args = CommandLine.arguments
if args.count == 2 && args[1] == "--init" {
    guard !fm.fileExists(atPath:publicFile.path), !fm.fileExists(atPath:file.path) else {
        print("Refusing to overwrite an existing signing identity.")
        exit(1)
    }
    try fm.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    let key = Curve25519.Signing.PrivateKey()
    umask(0o077)
    try key.rawRepresentation.write(to:file,options:.withoutOverwriting)
    try key.publicKey.rawRepresentation.base64EncodedString().write(to:publicFile,atomically:true,encoding:.utf8)
    print("Created local signing identity. Back up the private key securely.")
} else {
    guard args.count == 2 && args[1].hasSuffix(".zip") else {
        print("Usage: swift Scripts/sign-update.swift archive.zip")
        exit(1)
    }
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:file))
    let pinned = try String(contentsOf:publicFile,encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)
    guard key.publicKey.rawRepresentation.base64EncodedString() == pinned else {
        print("Signing identity does not match UpdatePublicKey.txt")
        exit(1)
    }
    let archive = URL(fileURLWithPath:args[1])
    let data = try Data(contentsOf:archive)
    let signature = try key.signature(for:data)
    guard key.publicKey.isValidSignature(signature,for:data) else { exit(1) }
    try signature.write(to:archive.appendingPathExtension("sig"),options:.atomic)
    print("Verified signature for " + archive.lastPathComponent)
}
