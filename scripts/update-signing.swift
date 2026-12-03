// Signs CryptoBeat updates so the app can check that a downloaded installer
// really comes from this project before installing it (Ed25519, CryptoKit).
//
//   Create the key pair (once):
//     swift scripts/update-signing.swift generate <private-key-file>
//     -> writes the private key (keep it secret, back it up) and prints the
//        public key (commit it as update-public-key.txt)
//
//   Sign an installer (build.sh does this when UPDATE_SIGNING_KEY is set):
//     UPDATE_SIGNING_KEY=<private key> swift scripts/update-signing.swift sign <pkg> <version>
//     -> prints the signature (base64)
//
//   Check a signature:
//     swift scripts/update-signing.swift verify <pkg> <version> <signature-file> <public-key-file>
//
// What is signed: "CryptoBeat <version>\n<SHA-256 of the pkg in hex>\n".
// Including the version stops an old installer being offered as a newer one.
// Must match Updater.signedMessage in CryptoBeat.swift.

import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func readText(_ path: String) -> String {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("Can't read \(path)") }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

func signedMessage(pkg: String, version: String) -> Data {
    guard let data = FileManager.default.contents(atPath: pkg) else { fail("Can't read \(pkg)") }
    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    return Data("CryptoBeat \(version)\n\(hash)\n".utf8)
}

let args = CommandLine.arguments
switch (args.count > 1 ? args[1] : "", args.count) {

case ("generate", 3):
    let path = args[2]
    if FileManager.default.fileExists(atPath: path) { fail("\(path) already exists; not overwriting it") }
    let key = Curve25519.Signing.PrivateKey()
    let dir = (path as NSString).deletingLastPathComponent
    if !dir.isEmpty {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
    }
    guard FileManager.default.createFile(atPath: path,
                                         contents: Data((key.rawRepresentation.base64EncodedString() + "\n").utf8),
                                         attributes: [.posixPermissions: 0o600]) else { fail("Can't write \(path)") }
    print(key.publicKey.rawRepresentation.base64EncodedString())

case ("sign", 4):
    guard let secret = ProcessInfo.processInfo.environment["UPDATE_SIGNING_KEY"],
          let raw = Data(base64Encoded: secret.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        fail("UPDATE_SIGNING_KEY is missing or not a valid key")
    }
    let signature = try key.signature(for: signedMessage(pkg: args[2], version: args[3]))
    print(signature.base64EncodedString())

case ("verify", 6):
    guard let signature = Data(base64Encoded: readText(args[4])),
          let raw = Data(base64Encoded: readText(args[5])),
          let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else {
        fail("Invalid signature or public key file")
    }
    guard key.isValidSignature(signature, for: signedMessage(pkg: args[2], version: args[3])) else {
        fail("Signature does NOT match")
    }
    print("Signature OK")

default:
    fail("""
        Usage:
          swift \(args[0]) generate <private-key-file>
          UPDATE_SIGNING_KEY=<key> swift \(args[0]) sign <pkg> <version>
          swift \(args[0]) verify <pkg> <version> <signature-file> <public-key-file>
        """)
}
