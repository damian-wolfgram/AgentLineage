import CryptoKit
import Darwin
import Foundation

enum UpdateError: String, LocalizedError {
  case network = "GitHub unavailable. Will retry later."
  case invalid = "Update verification failed. Kept this version."
  case location = "Install in ~/Applications to update automatically."
  case disk = "Couldn’t prepare the update. Check free space and permissions."
  case launch = "Startup check failed. Previous version restored."
  case restore = "Restore failed. Check the Updates backup folder."
  var errorDescription: String? { rawValue }
}

struct Release: Codable, Equatable {
  let version: String
  let build: Int
  let sha256: String
  let size: Int
  var archive: String { "AgentLineage-\(version)-macOS-arm64.zip" }
  struct Envelope: Codable {
    let payload: Data
    let signature: Data
  }
  static func parts(_ s: String) throws -> [Int] {
    let numbers = s.components(separatedBy: ".").compactMap(Int.init)
    guard numbers.count == 3, numbers.allSatisfy({ (0...999999).contains($0) }),
      numbers.map(String.init).joined(separator: ".") == s
    else { throw UpdateError.invalid }
    return numbers
  }
  static func verify(_ envelope: Data, key: Data, tag: String, current: String, build: Int) throws
    -> Release
  {
    guard let e = try? JSONDecoder().decode(Envelope.self, from: envelope),
      let pk = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
      pk.isValidSignature(e.signature, for: e.payload),
      let r = try? JSONDecoder().decode(Release.self, from: e.payload),
      tag == "v" + r.version, r.build > build, (1...67_108_864).contains(r.size),
      r.sha256.range(of: #"^[0-9a-f]{64}\z"#, options: .regularExpression) != nil,
      try parts(current).lexicographicallyPrecedes(parts(r.version))
    else { throw UpdateError.invalid }
    return r
  }
  func verifyArchive(_ file: URL) throws {
    let bytes = try Data(contentsOf: file)
    guard bytes.count == size,
      SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == sha256
    else { throw UpdateError.invalid }
  }
  static func nextCheck(last: Double, failed: Bool) -> Double {
    last + (failed ? 1800 : 21600)
  }
  static func due(_ now: Double, last: Double, failed: Bool) -> Bool {
    last <= 0 || now < last || now >= nextCheck(last: last, failed: failed)
  }
  static func delay(receiver: Bool, first: Double, now: Double) -> Double {
    receiver ? min(900, max(0, first + 900 - now)) : 0
  }
}

enum UpdatePolicy {
  static func checks(explicit: Bool?, returning: Bool) -> Bool {
    explicit ?? !returning
  }
  static func initialize(_ d: UserDefaults) {
    let explicit = d.object(forKey: "checkReleases") as? Bool
    let prefs = Bundle.main.bundleIdentifier.flatMap { d.persistentDomain(forName: $0) } ?? [:]
    let returning =
      prefs.keys.contains { !$0.hasPrefix("NS") && !$0.hasPrefix("Apple") }
      || fm.fileExists(atPath: directory.path)
    if explicit == nil {
      d.set(checks(explicit: explicit, returning: returning), forKey: "checkReleases")
    }
  }
  static func announce(build: Int, notified: Int, enabled: Bool, blocked: Bool) -> Bool {
    enabled && !blocked && build > notified
  }
  static func redirect(from: URL, installed: URL, current: Int, target: Int, managed: Bool) -> Bool
  {
    from.standardizedFileURL != installed.standardizedFileURL && current > 0
      && (target > current || (managed && target == current))
  }
  // Only completed updates and local deployment backups are eligible.
  static func archive(_ dir: URL, deployments: Bool) throws {
    let name = dir.lastPathComponent
    guard
      deployments
        ? name.hasPrefix("before-")
        : (UUID(uuidString: name) != nil
          && fm.fileExists(atPath: dir.appendingPathComponent("commit").path))
    else { return }
    let bundle = dir.appendingPathComponent("AgentLineage.app")
    let dest = dir.appendingPathComponent("AgentLineage.backup")
    guard !fm.fileExists(atPath: dest.path),
      (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
      fm.fileExists(atPath: bundle.path),
      dir.resolvingSymlinksInPath().path == dir.standardizedFileURL.path,
      bundle.resolvingSymlinksInPath().path == bundle.standardizedFileURL.path,
      let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
      info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
      info["CFBundleExecutable"] as? String == "AgentLineage"
    else { return }
    try fm.moveItem(at: bundle, to: dest)
  }
}

enum UpdateKit {
  static var installed: URL { home.appendingPathComponent("Applications/AgentLineage.app") }
  static func retireBackups() {
    #if !UPDATE_LAB
      guard app.standardizedFileURL.path == installed.path else { return }
    #endif
    for base in [root, root.deletingLastPathComponent().appendingPathComponent("Backups")] {
      guard let folders = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
      else { continue }
      for dir in folders {
        try? UpdatePolicy.archive(dir, deployments: base.lastPathComponent == "Backups")
      }
    }
  }
  static func preferredInstall() -> URL? {
    guard app.standardizedFileURL.path != installed.path,
      let info = NSDictionary(contentsOf: installed.appendingPathComponent("Contents/Info.plist")),
      let version = info["CFBundleShortVersionString"] as? String,
      let number = info["CFBundleVersion"] as? String, let target = Int(number)
    else { return nil }
    let managed = app.path.hasPrefix(root.deletingLastPathComponent().path + "/")
    guard
      UpdatePolicy.redirect(
        from: app, installed: installed, current: build, target: target, managed: managed),
      (try? check(installed, version: version, build: target)) != nil
    else { return nil }
    return installed
  }

  static let app = Bundle.main.bundleURL
  static let version =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  static let build =
    Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
  static let key =
    Data(base64Encoded: Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "")
    ?? Data()
  #if UPDATE_LAB
    static let root = app.deletingLastPathComponent().appendingPathComponent("Updates")
  #else
    static let root = directory.deletingLastPathComponent().appendingPathComponent("Updates")
  #endif
  static let repository = "damian-wolfgram/AgentLineage"
  static func run(_ tool: String, _ args: [String]) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw UpdateError.invalid }
  }
  static func folder(_ url: URL) throws {
    try fm.createDirectory(
      at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
  static func fetch(_ path: String, to file: URL, limit: Int) throws {
    #if UPDATE_LAB
      try fm.copyItem(at: root.appendingPathComponent("feed/" + file.lastPathComponent), to: file)
    #else
      do {
        try run(
          "/usr/bin/curl",
          [
            "-q", "--fail", "--silent", "--location", "--max-redirs", "5", "--proto", "=https",
            "--proto-redir", "=https", "--connect-timeout", "12", "--max-time", "90",
            "--max-filesize", String(limit), "-o", file.path, path,
          ])
      } catch { throw UpdateError.network }
    #endif
    guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else {
      throw UpdateError.invalid
    }
  }
  static func latest() throws -> Release? {
    struct Latest: Decodable {
      let tag_name: String
      let draft, prerelease: Bool
    }
    let dir = root.appendingPathComponent(UUID().uuidString)
    try folder(dir)
    defer { try? fm.removeItem(at: dir) }
    let meta = dir.appendingPathComponent("latest.json")
    try fetch(
      "https://api.github.com/repos/" + repository + "/releases/latest", to: meta, limit: 1_048_576)
    let release = try JSONDecoder().decode(Latest.self, from: Data(contentsOf: meta))
    let tag = release.tag_name
    guard !release.draft, !release.prerelease, tag.hasPrefix("v") else { throw UpdateError.invalid }
    guard
      try Release.parts(version).lexicographicallyPrecedes(Release.parts(String(tag.dropFirst())))
    else { return nil }
    let file = dir.appendingPathComponent("AgentLineage-update.json")
    try fetch(
      "https://github.com/" + repository + "/releases/download/" + tag + "/"
        + file.lastPathComponent, to: file, limit: 16384)
    return try Release.verify(
      Data(contentsOf: file), key: key, tag: tag, current: version, build: build)
  }
  static func check(_ bundle: URL, version: String, build: Int) throws {
    let data = try Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist"))
    guard
      let info = try PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any],
      info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
      info["CFBundleExecutable"] as? String == "AgentLineage",
      info["SUPublicEDKey"] as? String == key.base64EncodedString(),
      info["CFBundleShortVersionString"] as? String == version,
      info["CFBundleVersion"] as? String == String(build),
      fm.isExecutableFile(
        atPath: bundle.appendingPathComponent("Contents/Resources/agentlineage").path)
    else { throw UpdateError.invalid }
    try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", bundle.path])
  }
  static func prepare(_ release: Release, dir: URL) throws {
    #if !UPDATE_LAB
      guard
        app.standardizedFileURL.path
          == home.appendingPathComponent("Applications/AgentLineage.app").path
      else { throw UpdateError.location }
    #endif
    #if !arch(arm64)
      throw UpdateError.location
    #else
      try folder(dir)
      let zip = dir.appendingPathComponent(release.archive)
      try fetch(
        "https://github.com/" + repository + "/releases/download/v" + release.version + "/"
          + release.archive, to: zip, limit: release.size)
      try release.verifyArchive(zip)
      try run("/usr/bin/ditto", ["-xk", zip.path, dir.path])
      try fm.removeItem(at: zip)
      try check(
        dir.appendingPathComponent("AgentLineage.app"), version: release.version,
        build: release.build)
      try check(app, version: version, build: build)
    #endif
  }
  static func exchange(_ candidate: URL) throws {
    guard renamex_np(app.path, candidate.path, UInt32(RENAME_SWAP)) == 0 else {
      throw UpdateError.disk
    }
  }
}

// A bounded, display-only projection. Never act on a peer's version or schedule.
struct MacUpdate: Codable, Equatable {
  enum Phase: String, Codable {
    case unchecked, current, checking, available, scheduled, pending, installing, retry, blocked
  }
  let version: String
  let checked: Double?
  let target: String?
  let phase: Phase
  let nextCheck: Double?
  let installAfter: Double?

  var valid: Bool {
    guard (try? Release.parts(version)) != nil,
      [checked, nextCheck, installAfter].compactMap({ $0 }).allSatisfy({ (0...1e11).contains($0) }),
      (phase == .scheduled) == (installAfter != nil)
    else { return false }
    if let target { return (try? Release.parts(target)) != nil }
    return ![.scheduled, .available, .pending, .installing].contains(phase)
  }

  static func summary(
    version: String, now: Double, last: Double, attempt: Double,
    checks: Bool, automatic: Bool, retry: Bool, target: String?, blocked: Bool,
    busy: Bool, manual: Bool, receiver: Bool, seen: Double
  ) -> Self {
    let phase: Phase
    let next = checks ? Release.nextCheck(last: attempt, failed: retry) : nil
    var after: Double?
    if busy {
      phase = target == nil ? .checking : .installing
    } else if blocked {
      phase = .blocked
    } else if retry {
      phase = .retry
    } else if target != nil {
      if manual {
        phase = .pending
      } else if !checks || !automatic {
        phase = .available
      } else if receiver && seen > 0 && Release.delay(receiver: true, first: seen, now: now) > 0 {
        phase = .scheduled
        after = seen + Release.delay(receiver: true, first: seen, now: seen)
      } else {
        phase = .pending
      }
    } else {
      phase = last > 0 ? .current : .unchecked
    }
    return Self(
      version: version, checked: last > 0 ? last : nil, target: target, phase: phase,
      nextCheck: next, installAfter: after)
  }
}

extension MacUpdate {
  // Keep stale schedules out of diagnostics, just as the Macs tab does.
  func diagnostic(fresh: Bool) -> String {
    let iso = ISO8601DateFormatter()
    func time(_ t: Double) -> String { iso.string(from: Date(timeIntervalSince1970: t)) }
    var fields = ["v" + version, "last checked " + (checked.map(time) ?? "never")]
    guard fresh else { return "last known · " + fields.joined(separator: " · ") }
    fields.append(phase.rawValue + (target.map { " v" + $0 } ?? ""))
    if let after = installAfter {
      fields.append("install after " + time(after))
    } else if phase != .checking && phase != .installing && phase != .pending {
      fields.append(
        nextCheck.map { (phase == .retry ? "retry " : "next check ") + time($0) }
          ?? "auto-checks off")
    }
    return fields.joined(separator: " · ")
  }
}
