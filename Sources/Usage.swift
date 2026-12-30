import CryptoKit
import Foundation
import SQLite3

typealias ObjectMap = [String: Any]
func jsonMap(_ data: Data) -> ObjectMap {
  (try? JSONSerialization.jsonObject(with: data) as? ObjectMap) ?? [:]
}
func epoch(_ value: String?) -> Double? {
  guard let value else { return nil }
  let fmt = ISO8601DateFormatter()
  if let d = fmt.date(from: value) { return d.timeIntervalSince1970 }
  fmt.formatOptions.insert(.withFractionalSeconds)
  return fmt.date(from: value)?.timeIntervalSince1970
}
func usageTag(_ id: String) -> String {
  SHA256.hash(data: Data(("AgentLineage usage v1 " + id).utf8)).prefix(12).map {
    String(format: "%02x", $0)
  }.joined()
}
struct Budget: Codable, Identifiable, Equatable {
  let provider: Provider, account: String, window: String
  let left: Double, reset: Double, sampled: Double
  var desktop: Bool? = nil
  var automaticDesktop: Bool? = nil
  var id: String { provider.rawValue + "|" + account + "|" + window }
  func fresh(_ now: Double) -> Bool { reset > now && (-30...900).contains(now - sampled) }
  var validBudget: Bool {
    (0...100).contains(left) && (0...1e11).contains(reset) && (0...1e11).contains(sampled)
      && window.count <= 90 && account.count <= 64
  }
  // Prefer a current reading, then the lowest remaining percentage, then the earliest reset.
  static func headline(_ limits: [Budget], now: Double) -> Budget? {
    limits.min { a,b in
      if a.fresh(now) != b.fresh(now) { return a.fresh(now) }
      if !a.fresh(now), a.sampled != b.sampled { return a.sampled > b.sampled }
      if a.left != b.left { return a.left < b.left }
      return a.reset < b.reset
    }
  }
  func age(_ now: Double) -> String {
    let minutes = Int(max(0, now - sampled) / 60)
    if minutes == 0 { return "Just checked" }
    if minutes < 60 { return "Checked \(minutes)m ago" }
    if minutes < 1440 { return "Checked \(minutes / 60)h \(minutes % 60)m ago" }
    return "Checked \(minutes / 1440)d \(minutes / 60 % 24)h ago"
  }
  func countdown(_ now: Double) -> String {
    let mins = Int(ceil(max(0, reset - now) / 60))
    return mins >= 1440
      ? "\(mins/1440)d \(mins%1440/60)h" : mins >= 60 ? "\(mins/60)h \(mins%60)m" : "\(mins)m"
  }
}
struct Measure: Codable, Identifiable, Equatable {
  let provider: Provider, model: String
  var count = 0, tokens = 0
  var id: String { provider.rawValue + "|" + model }
}
struct UsageReport: Codable {
  var day: Double
  var asOf: Double
  var budgets: [Budget] = []
  var counts: [Measure] = []
  var validReport: Bool {
    (0...1e11).contains(day) && (0...1e11).contains(asOf) && budgets.count <= 100
      && budgets.allSatisfy { $0.validBudget } && counts.count <= 500
      && counts.allSatisfy {
        $0.model.count <= 96 && (0...100_000_000).contains($0.count)
          && (0...1_000_000_000_000_000).contains($0.tokens)
      }
  }
  static func merge(_ reports: [Self], day: Double, now: Double) -> Self {
    var limits = [String: Budget]()
    var sums = [String: Measure]()
    for report in reports where report.validReport {
      for q in report.budgets where q.reset > now && q.sampled <= now + 30 {
        if (limits[q.id]?.sampled ?? 0) < q.sampled { limits[q.id] = q }
      }
      guard report.day == day else { continue }
      for m in report.counts {
        var total = sums[m.id] ?? Measure(provider: m.provider, model: m.model)
        total.count += m.count
        total.tokens += m.tokens
        sums[m.id] = total
      }
    }
    return Self(
      day: day, asOf: reports.map { $0.asOf }.max() ?? 0,
      budgets: limits.values.sorted { $0.id < $1.id }, counts: sums.values.sorted { $0.id < $1.id })
  }
}
struct ThresholdLog: Codable {
  var sent = [String: Double]()
  mutating func check(_ q: Budget, levels: [Int], now: Double) -> Int? {
    guard q.fresh(now) else { return nil }
    sent = sent.filter { $0.value > now }
    let hit = levels.filter {
      Double($0) >= q.left && abs((sent[q.id + "#" + String($0)] ?? 0) - q.reset) > 90
    }
    for n in hit { sent[q.id + "#" + String(n)] = q.reset }
    return hit.min()
  }
}

// Only account quota commands, never a provider prompt. Close stdin and bound each process lifetime.
enum QuotaReader {
  static func invoke(_ name: String, _ args: [String], input: String = "") -> Data? {
    let paths = [home.path + "/.local/bin/", "/opt/homebrew/bin/", "/usr/local/bin/"]
    guard let path = paths.map({ $0 + name }).first(where: { fm.isExecutableFile(atPath: $0) })
    else { return nil }
    let task = Process()
    let out = Pipe()
    let request = Pipe()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = args
    task.currentDirectoryURL = home
    var vars = env
    vars["PATH"] = paths.joined(separator: ":") + ":/usr/bin:/bin:/usr/sbin:/sbin"
    task.environment = vars
    task.standardInput = request
    task.standardOutput = out
    task.standardError = FileHandle.nullDevice
    guard (try? task.run()) != nil else { return nil }
    defer { if task.isRunning { task.terminate() } }
    let writer = request.fileHandleForWriting
    try? writer.write(contentsOf: Data(input.utf8))
    if input.isEmpty { try? writer.close() }
    defer { try? writer.close() }
    let reader = out.fileHandleForReading
    var fd = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
    let stop = ProcessInfo.processInfo.systemUptime + 18
    var data = Data()
    while data.count < 1_048_576 {
      let ms = Int32(1000 * (stop - ProcessInfo.processInfo.systemUptime))
      guard ms > 0, poll(&fd, 1, ms) > 0 else { return nil }
      let part = reader.availableData
      if part.isEmpty { return input.isEmpty ? data : nil }
      data.append(part)
      if !input.isEmpty {
        while let newline = data.firstIndex(of: 10) {
          let line = Data(data[..<newline])
          data.removeSubrange(...newline)
          if jsonMap(line)["id"] as? Int == 2 { return line }
        }
      }
    }
    return nil
  }
  static let rpc = """
    {"method":"initialize","params":{"clientInfo":{"name":"agentlineage","version":"0.4.2"}},"id":1}
    {"method":"initialized"}
    {"method":"account/rateLimits/read","id":2}
    """ + "\n"
  static func codexLimits(_ data: Data, device: String, now: Double) -> [Budget] {
    guard let result = jsonMap(data)["result"] as? ObjectMap else { return [] }
    let account = usageTag(result["accountId"] as? String ?? device)
    var groups = result["rateLimitsByLimitId"] as? [String: ObjectMap] ?? [:]
    if groups.isEmpty { groups["codex"] = result["rateLimits"] as? ObjectMap }
    var output = [Budget]()
    for (name, group) in groups {
      for key in ["primary", "secondary"] {
        guard let w = group[key] as? ObjectMap, let used = w["usedPercent"] as? Double,
          let reset = w["resetsAt"] as? Double
        else { continue }
        let mins = w["windowDurationMins"] as? Int ?? 0
        let label =
          mins == 10080
          ? "Weekly" : mins == 300 ? "5 hours" : mins > 0 ? "\(mins) min" : key.capitalized
        let title = name == "codex" ? label : String(name.prefix(48)) + " · " + label
        output.append(
          Budget(
            provider: .codex, account: account, window: title, left: max(0, 100 - used),
            reset: reset, sampled: now))
      }
    }
    return output
  }
  static func claudeLimits(_ data: Data, device: String) -> [Budget] {
    let cfg = jsonMap(data)
    guard let c = cfg["cachedUsageUtilization"] as? ObjectMap, let t = c["fetchedAtMs"] as? Double,
      let limits = c["utilization"] as? [String: Any]
    else { return [] }
    let id = c["accountUuid"] as? String
    if let user = cfg["oauthAccount"] as? ObjectMap, let active = user["accountUuid"] as? String,
      active != id
    {
      return []
    }
    var output: [Budget] = limits.compactMap { key, value in
      guard key == "five_hour" || key.hasPrefix("seven_day"), let row = value as? ObjectMap,
        let used = row["utilization"] as? Double, let reset = epoch(row["resets_at"] as? String)
      else { return nil }
      let title =
        key == "five_hour"
        ? "5 hours"
        : key.replacingOccurrences(of: "seven_day", with: "Weekly").replacingOccurrences(
          of: "_", with: " "
        ).capitalized
      return Budget(
        provider: .claude, account: usageTag(id ?? device), window: title, left: max(0, 100 - used),
        reset: reset, sampled: t / 1000)
    }
    // Current Claude versions report named model limits in a separate array.
    for row in limits["limits"] as? [ObjectMap] ?? [] {
      guard let kind = row["kind"] as? String, let used = row["percent"] as? Double,
        let reset = epoch(row["resets_at"] as? String)
      else { continue }
      let title: String
      switch kind {
      case "session": title = "5 hours"
      case "weekly_all": title = "Weekly"
      case "weekly_scoped":
        guard let scope = row["scope"] as? ObjectMap, let model = scope["model"] as? ObjectMap,
          let name = model["display_name"] as? String, !name.isEmpty, name.count <= 60
        else { continue }
        title = "Weekly · " + name
      default: continue
      }
      output.removeAll {
        $0.window.replacingOccurrences(of: " · ", with: " ").lowercased()
          == title.replacingOccurrences(of: " · ", with: " ").lowercased()
      }
      output.append(
        Budget(
          provider: .claude, account: usageTag(id ?? device), window: title,
          left: max(0, 100 - used), reset: reset, sampled: t / 1000))
    }
    return output
  }
  static func agyLimits(_ data: Data, device: String, now: Double) -> [Budget] {
    guard let response = jsonMap(data)["response"] as? String else { return [] }
    return response.split(whereSeparator: { $0.isNewline }).compactMap { line in
      let f = line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
      guard f.count == 4, f[1].localizedCaseInsensitiveContains("remaining"), f[2].hasSuffix("%"),
        let n = Double(f[2].dropLast()), let reset = epoch(f[3]), !f[0].contains("@")
      else { return nil }
      let period = f[1].replacingOccurrences(of: " Limit Remaining", with: "")
      return Budget(
        provider: .agy, account: usageTag(device), window: f[0] + " · " + period, left: n,
        reset: reset, sampled: now)
    }
  }
}

// Incrementally read today's accounting events. Never persist text, session IDs or file paths.
final class UsageCounter {
  struct Cursor {
    var offset: Int64 = 0
    var model = "Unknown"
    var previous = 0
  }
  var cursors = [URL: Cursor](), seen = Set<String>(), totals = [String: Measure]()
  var day = 0.0
  let iso: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions.insert(.withFractionalSeconds)
    return f
  }()
  func consume(_ data: Data, claude: Bool, c: inout Cursor) {
    let d = jsonMap(data)
    guard let stamp = d["timestamp"] as? String else { return }
    if !claude, d["type"] as? String == "turn_context", let a = d["payload"] as? ObjectMap {
      c.model = a["model"] as? String ?? "Unknown"
      return
    }
    guard let t = iso.date(from: stamp)?.timeIntervalSince1970 ?? epoch(stamp), t >= day else {
      return
    }
    let amount: Int
    if claude {
      guard d["type"] as? String == "assistant", let m = d["message"] as? ObjectMap,
        let u = m["usage"] as? ObjectMap, let id = m["id"] as? String,
        let model = m["model"] as? String, model != "<synthetic>"
      else { return }
      amount = [
        "input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens",
      ].reduce(0) { $0 + (u[$1] as? Int ?? 0) }
      guard amount > 0, seen.insert(id).inserted else { return }
      c.model = model
    } else {
      guard let a = d["payload"] as? ObjectMap, a["type"] as? String == "token_count",
        let info = a["info"] as? ObjectMap, let total = info["total_token_usage"] as? ObjectMap,
        let n = total["total_tokens"] as? Int, n > 0, n != c.previous,
        let last = info["last_token_usage"] as? ObjectMap,
        let tokens = last["total_tokens"] as? Int, tokens > 0
      else { return }
      c.previous = n
      amount = tokens
    }
    let model = String(c.model.prefix(80))
    let row = Measure(provider: claude ? .claude : .codex, model: model)
    totals[row.id, default: row].tokens += amount
    totals[row.id, default: row].count += 1
  }
  func scanFile(_ file: URL, claude: Bool) {
    var c = cursors[file] ?? Cursor()
    guard let stream = fopen(file.path, "r") else { return }
    var line: UnsafeMutablePointer<CChar>?
    var size = 0
    defer {
      free(line)
      fclose(stream)
    }
    fseeko(stream, c.offset, SEEK_SET)
    while true {
      let n = getline(&line, &size, stream)
      guard n > 0, let line, line[n - 1] == 10 else { break }
      c.offset = ftello(stream)
      guard n < 16_000_000 else { continue }
      if claude {
        guard strstr(line, "\"usage\"") != nil else { continue }
      } else if strstr(line, "\"token_count\"") == nil && strstr(line, "\"turn_context\"") == nil {
        continue
      }
      consume(Data(bytesNoCopy: line, count: n, deallocator: .none), claude: claude, c: &c)
    }
    cursors[file] = c
  }
  func scan(_ date: Date) -> [Measure] {
    let start = Calendar.current.startOfDay(for: date).timeIntervalSince1970
    if start != day {
      day = start
      seen.removeAll()
      cursors.removeAll()
      totals.removeAll()
    }
    let keys: Set<URLResourceKey> = [
      .contentModificationDateKey, .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ]
    for claude in [true, false] {
      let root = home.appendingPathComponent(claude ? ".claude/projects" : ".codex/sessions")
      guard
        let files = fm.enumerator(
          at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
      else { continue }
      for case let url as URL in files where url.pathExtension == "jsonl" {
        guard let a = try? url.resourceValues(forKeys: keys), a.isRegularFile == true,
          a.isSymbolicLink != true,
          (a.contentModificationDate?.timeIntervalSince1970 ?? 0) >= start,
          Int64(a.fileSize ?? 0) > (cursors[url]?.offset ?? 0)
        else { continue }
        scanFile(url, claude: claude)
      }
    }
    var counts = Array(totals.values)
    if let n = agyToday(start) {
      counts.append(Measure(provider: .agy, model: "Active conversations", count: n))
    }
    return counts.sorted { $0.id < $1.id }
  }
  func agyToday(_ start: Double) -> Int? {
    var ids = Set<String>()
    var found = false
    for folder in ["antigravity", "antigravity-cli"] {
      let url = home.appendingPathComponent(".gemini/" + folder + "/conversation_summaries.db")
      guard fm.fileExists(atPath: url.path) else { continue }
      var db: OpaquePointer?
      var stmt: OpaquePointer?
      defer {
        sqlite3_finalize(stmt)
        sqlite3_close(db)
      }
      let wal =
        fm.fileExists(atPath: url.path + "-wal") || fm.fileExists(atPath: url.path + "-journal")
      guard
        sqlite3_open_v2(
          wal ? url.path : url.absoluteString + "?immutable=1", &db,
          SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
        sqlite3_prepare_v2(
          db,
          "SELECT conversation_id FROM conversation_summaries WHERE CAST(strftime('%s',last_modified_time) AS INTEGER)>=?",
          -1, &stmt, nil) == SQLITE_OK
      else { continue }
      sqlite3_bind_int64(stmt, 1, Int64(start))
      while sqlite3_step(stmt) == SQLITE_ROW {
        if let p = sqlite3_column_text(stmt, 0) { ids.insert(String(cString: p)) }
      }
      found = true
    }
    return found ? ids.count : nil
  }
}
// A manually observed Desktop reading stays separate from Claude Code's files.
struct DesktopQuota: Codable {
  let sampled: Double
  let account: String
  var limits: [Budget]
  static let file = directory.deletingLastPathComponent().appendingPathComponent("ClaudeDesktopQuota.json")

  static func account(_ config: Data) -> String? {
    guard let user = jsonMap(config)["oauthAccount"] as? ObjectMap,
      let id = user["accountUuid"] as? String, !id.isEmpty else { return nil }
    return usageTag(id)
  }

  static func capture(_ fields: [String], config: Data, now: Double) -> Self? {
    guard let account = account(config), let stamp = fields.first, let sampled = epoch(stamp),
      (-30...900).contains(now - sampled), fields.count >= 4, (fields.count - 1) % 3 == 0
    else { return nil }
    var limits: [Budget] = []
    for i in stride(from: 1, to: fields.count, by: 3) {
      let name = fields[i]
      guard name == "5 hours" || name == "Weekly" || name.hasPrefix("Weekly · "),
        let used = Int(fields[i+1]), (0...100).contains(used),
        let reset = epoch(fields[i+2]), reset > now, reset <= sampled + 604800,
        !limits.contains(where: { $0.window == name }) else { return nil }
      let value = Budget(provider: .claude, account: account, window: name,
        left: Double(100-used), reset: reset, sampled: sampled, desktop: true)
      guard value.validBudget else { return nil }
      limits.append(value)
    }
    return Self(sampled: sampled, account: account, limits: limits)
  }

  func select(_ current: [Budget], config: Data, now: Double) -> [Budget] {
    guard Self.account(config) == account, sampled <= now + 30,
      limits.allSatisfy({ $0.validBudget && $0.provider == .claude && $0.account == account
        && $0.sampled == sampled && $0.desktop == true }),
      !current.contains(where: { $0.sampled >= sampled })
    else { return current }
    return limits
  }
}

final class UsageReader {
  let counter = UsageCounter()
  var cached = [Budget](), lastCheck = 0.0
  func read(_ device: String, force: Bool = false) -> UsageReport {
    let date = Date()
    let now = date.timeIntervalSince1970
    if force || now - lastCheck >= 300 || now < lastCheck {
      lastCheck = now
      if let data = QuotaReader.invoke("codex", ["app-server"], input: QuotaReader.rpc) {
        let q = QuotaReader.codexLimits(data, device: device, now: now)
        if !q.isEmpty {
          cached.removeAll { $0.provider == .codex }
          cached += q
        }
      }
      if let data = QuotaReader.invoke("agy", ["usage", "--json"]) {
        let q = QuotaReader.agyLimits(data, device: device, now: now)
        if !q.isEmpty {
          cached.removeAll { $0.provider == .agy }
          cached += q
        }
      }
    }
    let config = (try? Data(contentsOf: home.appendingPathComponent(".claude.json"))) ?? Data()
    var c = QuotaReader.claudeLimits(config, device: device)
    if let data = try? Data(contentsOf: DesktopQuota.file),
      let reading = try? JSONDecoder().decode(DesktopQuota.self, from: data) {
      c = reading.select(c, config: config, now: now)
    }
    let counts = counter.scan(date)
    return UsageReport(
      day: counter.day, asOf: now,
      budgets: (cached + c).filter { $0.reset > now && $0.validBudget }, counts: counts)
  }
}
