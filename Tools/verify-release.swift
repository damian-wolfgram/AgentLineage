import CryptoKit
import Foundation

struct Envelope: Decodable { let payload, signature: Data }
struct Asset: Decodable {
  let version, sha256: String
  let build, size: Int
}
let args = CommandLine.arguments
let e = try JSONDecoder().decode(
  Envelope.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: args[2])!)
guard publicKey.isValidSignature(e.signature, for: e.payload) else { exit(1) }
let item = try JSONDecoder().decode(Asset.self, from: e.payload)
let zip = URL(fileURLWithPath: args[3])
let archive = try Data(contentsOf: zip)
guard zip.lastPathComponent == "AgentLineage-" + item.version + "-macOS-arm64.zip",
  archive.count == item.size,
  SHA256.hash(data: archive).map({ String(format: "%02x", $0) }).joined() == item.sha256
else { exit(2) }
print("Verified Ed25519 signature and archive · v\(item.version) build \(item.build)")
