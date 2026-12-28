import CryptoKit
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let secret = Curve25519.Signing.PrivateKey()
let fm = FileManager.default
func run(_ tool: String, _ args: [String]) throws {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/" + tool)
  p.arguments = args
  try p.run()
  p.waitUntilExit()
  precondition(p.terminationStatus == 0)
}
for scenario in ["upgrade", "rollback"] {
  let dir = root.appendingPathComponent(scenario)
  let feed = dir.appendingPathComponent("Updates/feed")
  let id = "local.agentlineage.lab." + UUID().uuidString
  try fm.createDirectory(at: feed, withIntermediateDirectories: true)
  for build in [10, 11] {
    let app = (build == 10 ? dir : feed).appendingPathComponent("AgentLineage.app")
    try fm.copyItem(at: root.appendingPathComponent("base/AgentLineage.app"), to: app)
    let plist = app.appendingPathComponent("Contents/Info.plist")
    var info =
      try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil)
      as! [String: Any]
    info["CFBundleIdentifier"] = id
    info["SUPublicEDKey"] = secret.publicKey.rawRepresentation.base64EncodedString()
    info["CFBundleShortVersionString"] = build == 10 ? "0.5.0" : "0.5.1"
    info["CFBundleVersion"] = String(build)
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(
      to: plist)
    try run("codesign", ["--force", "--sign", "-", app.path])
  }
  let archive = feed.appendingPathComponent("AgentLineage-0.5.1-macOS-arm64.zip")
  try run(
    "ditto",
    [
      "-ck", "--keepParent", "--norsrc", "--noextattr",
      feed.appendingPathComponent("AgentLineage.app").path, archive.path,
    ])
  let data = try Data(contentsOf: archive)
  let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  let payload = try JSONSerialization.data(withJSONObject: [
    "version": "0.5.1", "build": 11, "size": data.count, "sha256": hash,
  ])
  let signed = ["payload": payload, "signature": try secret.signature(for: payload)]
  try JSONEncoder().encode(signed).write(
    to: feed.appendingPathComponent("AgentLineage-update.json"))
  try Data(#"{"tag_name":"v0.5.1","draft":false,"prerelease":false}"#.utf8).write(
    to: feed.appendingPathComponent("latest.json"))
  if scenario == "rollback" {
    try Data().write(to: dir.appendingPathComponent("Updates/fail-start"))
  }
}
