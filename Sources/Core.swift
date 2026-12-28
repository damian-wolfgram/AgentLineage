import Darwin
import Foundation

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let env = ProcessInfo.processInfo.environment
let directory = home.appendingPathComponent("Library/Application Support/AgentLineage/Runs")
let codex = home.appendingPathComponent(".codex")
let sessions = home.appendingPathComponent(".claude/sessions")
func valid(_ id: String?) -> String? {
  guard let id, UUID(uuidString: id) != nil else { return nil }
  return id.lowercased()
}
func infer(_ folder: String) -> String? {
  let root = codex.appendingPathComponent("visualizations").path + "/"
  guard folder.hasPrefix(root) else { return nil }
  let parts = folder.dropFirst(root.count).split(separator: "/")
  guard parts.count >= 4 else { return nil }
  return valid(String(parts[3]))
}
func processStart(_ pid: Int32) -> Double? {
  guard pid > 0 else { return nil }
  var b = proc_bsdinfo()
  let size = Int32(MemoryLayout<proc_bsdinfo>.size)
  guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &b, size) == size, b.pbi_uid == getuid() else {
    return nil
  }
  return Double(b.pbi_start_tvsec) + Double(b.pbi_start_tvusec) / 1e6
}
// Refresh only when Codex has actually updated its local title index.
final class TitleIndex {
  private var last: Date?
  private var cache = [String: String]()
  func read() -> [String: String] {
    let file = codex.appendingPathComponent("session_index.jsonl")
    let changed = try? file.resourceValues(forKeys: [.contentModificationDateKey])
      .contentModificationDate
    if let changed, changed == last { return cache }
    last = changed
    cache = names()
    return cache
  }
}
func names() -> [String: String] {
  var titles = [String: String]()
  if let index = try? String(
    contentsOf: codex.appendingPathComponent("session_index.jsonl"), encoding: .utf8)
  {
    for line in index.split(separator: "\n") {
      if let row = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
        let id = valid(row["id"] as? String), let title = row["thread_name"] as? String
      {
        titles[id] = title
      }
    }
  }
  return titles
}
struct Run: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var pid: Int32
  var birth: Double
  var start: Double
  var thread: String?
  var label: String
  var path: String
  var model: String?
  var report: String?
  var tracked: Bool
  var end: Double?
  var code: Int32?
  var state = "Running"
  var provider: Provider?
  var origin: String?
  var attribution: String?
  var project: String?
  var parentID: String?
  var parentLabel: String?
  var childID: String?
  var nativeSession: String?
  var nativeChildIDs: [String]?
  var live: Bool { end == nil }
  var status: String {
    if engine == .agy && childID != nil { return state }
    guard !live else { return state }
    guard let code else { return "Ended" }
    return code == 0 ? "Completed" : "Exit \(code)"
  }
  func duration(_ now: Double) -> String {
    let s = max(0, Int((end ?? now) - start))
    return s >= 3600 ? "\(s/3600)h \(s/60%60)m" : s >= 60 ? "\(s/60)m \(s%60)s" : "\(s)s"
  }
  func save(_ dir: URL = directory) throws {
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(self).write(
      to: dir.appendingPathComponent(id + ".json"), options: .atomic)
  }
}
func records(_ dir: URL = directory) throws -> [Run] {
  if !fm.fileExists(atPath: dir.path) { return [] }
  return try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).compactMap { file in
    guard file.pathExtension == "json",
      valid(file.deletingPathExtension().lastPathComponent) != nil,
      let data = try? Data(contentsOf: file),
      let r = try? JSONDecoder().decode(Run.self, from: data),
      r.id + ".json" == file.lastPathComponent
    else { return nil }
    return r
  }
}
struct Session: Decodable {
  let pid: Int32, cwd: String, startedAt: Double
  let sessionId: String?, entrypoint: String?, status: String?, model: String?
  var activity: String {
    switch status {
    case "busy": return "Busy"
    case "idle": return "Idle"
    case "waiting", "waiting_for_input", "needs_input": return "Waiting"
    default: return "Running"
    }
  }
}
func discover(_ dir: URL = sessions) throws -> [Int32: Session] {
  var result = [Int32: Session]()
  if !fm.fileExists(atPath: dir.path) { return result }
  for url in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
  where url.pathExtension == "json" {
    guard let pid = Int32(url.deletingPathExtension().lastPathComponent),
      let data = try? Data(contentsOf: url),
      let s = try? JSONDecoder().decode(Session.self, from: data),
      s.entrypoint == "sdk-cli", s.pid == pid, let birth = processStart(pid),
      birth <= s.startedAt / 1000 + 1
    else { continue }
    result[pid] = s
  }
  return result
}
func scan(_ dir: URL = directory, _ source: URL = sessions) throws -> [Run] {
  var active = try discover(source)
  var rows = [Run]()
  let now = Date().timeIntervalSince1970
  let saved = try records(dir)
  let system = source == sessions
  var processes = system ? detectedProcesses() : [:]
  for pid in active.keys { processes[pid] = .claude }
  let registered = Set(
    saved.filter { $0.tracked && $0.childID == nil }.map { "\($0.pid)/\($0.birth)" })
  for var run in saved {
    if run.project == nil { run.project = projectPath(run.path) }
    if !run.tracked && registered.contains("\(run.pid)/\(run.birth)") {
      try? fm.removeItem(at: dir.appendingPathComponent(run.id + ".json"))
      continue
    }
    if run.live {
      if let birth = processStart(run.pid), abs(birth - run.birth) < 0.001 {
        if run.childID == nil { processes.removeValue(forKey: run.pid) }
        if run.childID == nil, let s = active.removeValue(forKey: run.pid) {
          run.state = s.activity
          run.model = run.model ?? s.model
        }
      } else {
        // Preserve an unknown exit status when the launcher disappears.
        run.end = now
        if !run.tracked {
          try run.save(dir)
        } else {
          // Never overwrite the launcher's exit code during a concurrent refresh.
          let stamp = dir.appendingPathComponent(run.id + ".ended")
          if let mark = try? stamp.resourceValues(forKeys: [.creationDateKey]).creationDate {
            run.end = mark.timeIntervalSince1970
          } else {
            try? Data().write(to: stamp, options: .withoutOverwriting)
          }
        }
      }
    }
    if let end = run.end, end < now - 7 * 86400 {
      try? fm.removeItem(at: dir.appendingPathComponent(run.id + ".ended"))
      try? fm.removeItem(at: dir.appendingPathComponent(run.id + ".json"))
    } else {
      rows.append(run)
    }
  }
  // Resolve producers before descendants even when both first appear in this scan.
  let ordered = processes.sorted { (processStart($0.key) ?? 0) < (processStart($1.key) ?? 0) }
  for (pid, provider) in ordered {
    let ref = ProcessRef(pid: pid)
    guard let birth = processStart(pid) else { continue }
    let path = active[pid]?.cwd ?? ref.cwd
    let label =
      path.isEmpty ? provider.rawValue + " CLI" : URL(fileURLWithPath: path).lastPathComponent
    var r = Run(
      pid: pid, birth: birth, start: birth, thread: infer(path), label: label, path: path,
      model: active[pid]?.model, tracked: false, state: active[pid]?.activity ?? "Running")
    r.provider = provider
    r.project = projectPath(path)
    if system { resolveParent(&r, rows, ref.ancestors()) }
    try r.save(dir)
    rows.append(r)
  }
  if system {
    let children = nativeChildren(now).map { linkChild($0, to: rows) }
    rows += children
  }
  return rows.sorted { ($0.end ?? $0.start) > ($1.end ?? $1.start) }
}
