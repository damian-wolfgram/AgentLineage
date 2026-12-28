import Foundation

// Aggregated diagnostics only. Never retain the command stream or the subscription identity.
enum ClaudeOutcome: String, Codable {
  case verified, unavailable, unsupported, unsafe
}
struct ClaudeSchedule: Codable {
  var lastAttempt = 0.0, lastVerified = 0.0, retryAfter = 0.0
  var failures = 0, verified = 0
  var outcome: ClaudeOutcome?
  func due(now: Double, opened: Bool) -> Bool {
    guard outcome != .unsafe, now >= retryAfter else { return false }
    if lastAttempt == 0 { return true }
    return now - lastAttempt >= (opened ? 120 : 300)
  }
  mutating func record(_ result: ClaudeOutcome, now: Double) {
    lastAttempt = now
    outcome = result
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
  static let version = "2.1.358 (Claude Code)"
  static let args = [
    "--", "-p", "/usage", "--safe-mode", "--strict-mcp-config", "--tools", "",
    "--no-session-persistence", "--verbose", "--output-format", "stream-json",
  ]
  static func visible(_ run: Run) -> Bool {
    !(run.engine == .claude && run.tracked && run.label.hasPrefix(prefix)
      && UUID(uuidString: String(run.label.dropFirst(prefix.count))) != nil)
  }
  static func validate(_ data: Data) -> ClaudeOutcome {
    let frames = data.split(separator: 10).map { jsonMap(Data($0)) }
    let results = frames.filter { $0["type"] as? String == "result" }
    guard results.count == 1, let final = results.first else { return .unavailable }
    guard final["num_turns"] as? Int == 0, final["duration_api_ms"] as? Int == 0,
      final["total_cost_usd"] as? Double == 0,
      (final["modelUsage"] as? ObjectMap)?.isEmpty == true,
      let u = final["usage"] as? ObjectMap,
      ["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
        .allSatisfy({ u[$0] as? Int == 0 })
    else { return .unsafe }
    guard final["subtype"] as? String == "success", final["is_error"] as? Bool == false,
      let report = frames.compactMap({ $0["usage_report"] as? ObjectMap }).first,
      let session = report["session"] as? ObjectMap
    else { return .unavailable }
    guard session["total_cost_usd"] as? Double == 0, session["total_api_duration_ms"] as? Int == 0,
      (session["model_usage"] as? ObjectMap)?.isEmpty == true
    else { return .unsafe }
    guard let limits = report["rate_limits"] as? ObjectMap,
      let rows = limits["limits"] as? [ObjectMap],
      rows.contains(where: { $0["percent"] is NSNumber && $0["resets_at"] is String })
    else { return .unavailable }
    return .verified
  }
  static func run() -> ClaudeOutcome {
    // Require the tested CLI and fixed built-in command. Never fall back to a natural-language prompt.
    guard fm.isExecutableFile(atPath: home.path + "/.local/bin/agentlineage"),
      let data = QuotaReader.invoke("claude", ["--version"]),
      String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        == version
    else { return .unsupported }
    let start = Date().timeIntervalSince1970
    guard let stream = QuotaReader.invoke("agentlineage", [prefix + UUID().uuidString] + args)
    else { return .unavailable }
    let result = validate(stream)
    guard result == .verified else { return result }
    guard let file = try? Data(contentsOf: home.appendingPathComponent(".claude.json")),
      QuotaReader.claudeLimits(file, device: "local").contains(where: {
        $0.sampled >= start - 1 && $0.reset > start
      })
    else { return .unavailable }
    return .verified
  }
}
