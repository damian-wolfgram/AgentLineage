import CoreFoundation
import Foundation

// Aggregated diagnostics only. Never retain the command stream or the subscription identity.
enum ClaudeOutcome: String, Codable {
  case verified, unavailable, unsupported, unsafe
}
enum ClaudeDiagnostic: String, Codable {
  case initializationTimeout, initializationEnded, missingCommand, incompleteReply
  case unverifiedAccounting, missingReport, unavailableLimits, cachePending, delayedExit
}

struct ClaudeSchedule: Codable {
  var diagnostic: ClaudeDiagnostic?
  var lastAttempt = 0.0, lastVerified = 0.0, retryAfter = 0.0
  var failures = 0, verified = 0
  var outcome: ClaudeOutcome?
  var installation: String?
  var version: String?
  var history: [String: ClaudeOutcome]?
  // A verified report may precede the CLI's disk write. Reconcile it on the next
  // local read without issuing another usage request or clearing a safety stop.
  mutating func reconcileCache(_ budgets: [Budget], now: Double) -> Bool {
    guard outcome == .unavailable, diagnostic == .cachePending,
      budgets.contains(where: {
        $0.provider == .claude && $0.desktop != true && $0.validBudget && $0.sampled >= lastAttempt - 1 && $0.fresh(now)
      })
    else { return false }
    diagnostic = nil
    if let version { history?[version] = .verified }
    record(.verified, now: now)
    return true
  }
  var blocked: Bool { outcome == .unsafe || (outcome == .unsupported && installation != "absent") }
  func needsCheck(_ identity: String, now: Double, opened: Bool) -> Bool {
    // An installation change invalidates the old refresh schedule.
    if installation != identity { return true }
    return !blocked && due(now: now, opened: opened)
  }
  mutating func finish(_ result: ClaudeCheck, now: Double) -> Bool {
    let previous = outcome
    let oldVersion = version
    if installation == nil && outcome == .unsafe {
      var versions = history ?? [:]
      versions["2.1.358"] = .unsafe
      history = versions
    }
    if installation != result.identity { failures = 0 }
    diagnostic = result.diagnostic
    installation = result.identity
    version = result.version
    if let v = result.version {
      var versions = history ?? [:]
      versions[v] = result.outcome
      history = versions
    }
    record(result.outcome, now: now)
    return result.outcome != .verified && (previous != outcome || oldVersion != version)
  }
  func allows(_ candidate: String) -> Bool {
    if installation == nil && outcome == .unsafe && candidate == "2.1.358" { return false }
    return history?[candidate] != .unsafe && history?[candidate] != .unsupported
  }
  func due(now: Double, opened: Bool) -> Bool {
    guard !blocked, now >= retryAfter else { return false }
    if lastAttempt == 0 { return true }
    return now - lastAttempt >= (opened ? 120 : 300)
  }
  mutating func record(_ result: ClaudeOutcome, now: Double) {
    lastAttempt = now
    outcome = result
    if blocked {
      retryAfter = 0
      return
    }
    if result == .verified {
      lastVerified = now
      verified += 1
      failures = 0
      retryAfter = 0
    } else {
      failures = min(failures + 1, 5)
      retryAfter = now + min(3600, 300 * pow(2.0, Double(failures - 1)))
    }
  }
  static var saved: Self {
    guard let d = UserDefaults.standard.data(forKey: "claudeChecks"),
      let v = try? JSONDecoder().decode(Self.self, from: d)
    else { return Self() }
    return v
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "claudeChecks") }
}
enum ClaudeRefresh {
  static let prefix = "AgentLineage quota check · "
  static let args = [
    "--", "-p", "--input-format", "stream-json", "--safe-mode", "--strict-mcp-config", "--tools",
    "",
    "--no-session-persistence", "--verbose", "--output-format", "stream-json",
  ]
  static func visible(_ run: Run) -> Bool {
    !(run.engine == .claude && run.tracked && run.label.hasPrefix(prefix)
      && UUID(uuidString: String(run.label.dropFirst(prefix.count))) != nil)
  }
  static func validate(_ data: Data) -> ClaudeOutcome {
    func zero(_ value: Any?) -> Bool {
      guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
        return false
      }
      return number.doubleValue == 0
    }
    let frames = data.split(separator: 10).map { jsonMap(Data($0)) }
    let results = frames.filter { $0["type"] as? String == "result" }
    guard results.count == 1, let final = results.first, frames.allSatisfy({ !$0.isEmpty }) else {
      return .unsafe
    }
    guard zero(final["num_turns"]), zero(final["duration_api_ms"]),
      zero(final["total_cost_usd"]),
      (final["modelUsage"] as? ObjectMap)?.isEmpty == true,
      let u = final["usage"] as? ObjectMap,
      ["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
        .allSatisfy({ zero(u[$0]) })
    else { return .unsafe }
    guard final["subtype"] as? String == "success", final["is_error"] as? Bool == false else {
      return .unavailable
    }
    guard
      let report = frames.compactMap({ $0["usage_report"] as? ObjectMap }).first,
      let session = report["session"] as? ObjectMap
    else { return .unsupported }
    guard zero(session["total_cost_usd"]), zero(session["total_api_duration_ms"]),
      (session["model_usage"] as? ObjectMap)?.isEmpty == true
    else { return .unsafe }
    guard let limits = report["rate_limits"] as? ObjectMap,
      let rows = limits["limits"] as? [ObjectMap],
      rows.contains(where: { $0["percent"] is NSNumber && $0["resets_at"] is String })
    else { return .unavailable }
    return .verified
  }
  // A complete terminal result can arrive before the CLI closes stdout.
  // An interrupted request without complete accounting must never be replayed.
  static func complete(
    _ data: Data, timedOut: Bool, cacheCurrent: () -> Bool
  ) -> (ClaudeOutcome, ClaudeDiagnostic?) {
    let outcome = validate(data)
    switch outcome {
    case .unsafe:
      return (.unsafe, timedOut ? .incompleteReply : .unverifiedAccounting)
    case .unsupported: return (.unsupported, .missingReport)
    case .unavailable: return (.unavailable, .unavailableLimits)
    case .verified:
      guard cacheCurrent() else { return (.unavailable, .cachePending) }
      return (.verified, timedOut ? .delayedExit : nil)
    }
  }

  static func check(
    _ binary: ClaudeBinary?, schedule: ClaudeSchedule, base: URL = home, timeout: Double = 25
  ) -> ClaudeCheck {
    guard let binary else {
      return ClaudeCheck(identity: "absent", version: nil, outcome: .unsupported)
    }
    let initial = ClaudeCheck(identity: binary.identity, version: nil, outcome: .unavailable)
    let launcher = base.appendingPathComponent(".local/bin/agentlineage")
    guard fm.isExecutableFile(atPath: launcher.path) else { return initial }
    var vars = env
    for key in [
      "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL", "CLAUDE_CODE_OAUTH_TOKEN",
      "CLAUDE_CONFIG_DIR",
    ] where vars[key] != nil { return initial }
    vars["DISABLE_AUTOUPDATER"] = "1"
    vars["PATH"] =
      binary.path.deletingLastPathComponent().path + ":" + (vars["PATH"] ?? "/usr/bin:/bin")
    let task = Process()
    let request = Pipe()
    let reply = Pipe()
    task.executableURL = launcher
    task.currentDirectoryURL = base
    task.arguments = [prefix + UUID().uuidString] + args
    task.environment = vars
    task.standardInput = request
    task.standardOutput = reply
    task.standardError = FileHandle.nullDevice
    let write = request.fileHandleForWriting
    let read = reply.fileHandleForReading
    var check = initial
    let id = UUID().uuidString
    let start = Date().timeIntervalSince1970
    var sent = false
    do {
      try task.run()
      defer {
        try? write.close()
        if task.isRunning { task.terminate() }
      }
      try write.write(
        contentsOf: Data(
          ("{\"type\":\"control_request\",\"request_id\":\"" + id
            + "\",\"request\":{\"subtype\":\"initialize\"}}\n").utf8))
      var fd = pollfd(fd: read.fileDescriptor, events: Int16(POLLIN), revents: 0)
      let end = ProcessInfo.processInfo.systemUptime + timeout
      var pending = Data()
      var stream = Data()
      var bytes = [UInt8](repeating: 0, count: 16384)
      func finishReply(timedOut: Bool) -> ClaudeCheck {
        guard sent else {
          check.diagnostic = timedOut ? .initializationTimeout : .initializationEnded
          return check
        }
        (check.outcome, check.diagnostic) = complete(stream + pending, timedOut: timedOut) {
          guard binary.unchanged,
            let file = try? Data(contentsOf: base.appendingPathComponent(".claude.json"))
          else { return false }
          return QuotaReader.claudeLimits(file, device: "local").contains {
            $0.validBudget && $0.sampled >= start - 1 && $0.fresh(Date().timeIntervalSince1970)
          }
        }
        return check
      }
      while pending.count + stream.count < 1_048_576 {
        let ms = Int32(1000 * (end - ProcessInfo.processInfo.systemUptime))
        if ms <= 0 { return finishReply(timedOut: true) }
        let ready = poll(&fd, 1, ms)
        if ready == 0 { return finishReply(timedOut: true) }
        if ready < 0 && errno == EINTR { continue }
        guard ready > 0, fd.revents & Int16(POLLERR | POLLNVAL) == 0 else { return check }
        let length = Darwin.read(fd.fd, &bytes, bytes.count)
        if length < 0 && errno == EINTR { continue }
        guard length >= 0 else { return check }
        let chunk = Data(bytes.prefix(length))
        if chunk.isEmpty { return finishReply(timedOut: false) }
        if sent {
          stream.append(chunk)
          continue
        }
        pending.append(chunk)
        while let i = pending.firstIndex(of: 10) {
          let frame = jsonMap(Data(pending[..<i]))
          pending.removeSubrange(...i)
          guard frame["type"] as? String == "control_response" else { continue }
          guard binary.unchanged else { return check }
          guard let info = handshake(frame, id: id) else {
            check.diagnostic = .initializationEnded
            return check
          }
          check.version = info.version
          guard schedule.allows(info.version) else {
            check.outcome = schedule.history?[info.version] ?? .unsafe
            return check
          }
          guard info.supportsUsage else {
            check.diagnostic = .missingCommand
            check.outcome = .unsupported
            return check
          }
          // No user input is sent until this very process reports the built-in command.
          check.outcome = .unsafe
          check.diagnostic = .incompleteReply
          let message =
            #"{"type":"user","message":{"role":"user","content":"/usage"},"session_id":"","parent_tool_use_id":null}"#
          try write.write(contentsOf: Data((message + "\n").utf8))
          sent = true
          try write.close()
          stream = pending
          pending = Data()
          break
        }
      }
    } catch { return check }
    return check
  }
  static func handshake(_ frame: ObjectMap, id: String) -> (version: String, supportsUsage: Bool)? {
    guard frame["type"] as? String == "control_response",
      let response = frame["response"] as? ObjectMap, response["request_id"] as? String == id,
      response["subtype"] as? String == "success", let info = response["response"] as? ObjectMap,
      let version = info["claude_code_version"] as? String,
      version.range(of: #"^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}\z"#, options: .regularExpression)
        != nil,
      let commands = info["commands"] as? [ObjectMap]
    else { return nil }
    return (version, commands.contains { $0["name"] as? String == "usage" })
  }
}

struct ClaudeCheck {
  let identity: String
  var version: String?
  var outcome: ClaudeOutcome
  var diagnostic: ClaudeDiagnostic? = nil
}
struct ClaudeBinary {
  let path: URL, identity: String
  init?(_ file: URL) {
    let actual = file.resolvingSymlinksInPath()
    guard fm.isExecutableFile(atPath: file.path),
      let attrs = try? fm.attributesOfItem(atPath: actual.path),
      let inode = attrs[.systemFileNumber] as? NSNumber, let size = attrs[.size] as? NSNumber,
      let date = attrs[.modificationDate] as? Date
    else { return nil }
    path = file
    identity = usageTag(
      [actual.path, inode.stringValue, size.stringValue, String(date.timeIntervalSince1970)].joined(
        separator: "|"))
  }
  var unchanged: Bool { ClaudeBinary(path)?.identity == identity }
  static func installed() -> Self? {
    for folder in [home.path + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"] {
      if let c = Self(URL(fileURLWithPath: folder + "/claude")) { return c }
    }
    return nil
  }
}
