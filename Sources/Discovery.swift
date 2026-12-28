import Darwin
import Foundation
import SQLite3

enum Provider: String, Codable, CaseIterable {
  case claude = "Claude"
  case codex = "Codex"
  case agy = "Antigravity"
  var binary: String {
    switch self {
    case .claude: return "claude"
    case .codex: return "codex"
    case .agy: return "agy"
    }
  }
  static func named(_ s: String) -> Provider? {
    allCases.first { $0.binary == s || $0.rawValue.lowercased() == s }
  }
  func headless(_ args: [String]) -> Bool {
    var i = 0
    while i < args.count {
      let flag = args[i]
      i += 1
      if flag == "--" { break }
      if self == .codex {
        if !flag.hasPrefix("-") { return flag == "exec" || flag == "e" }
      } else if ["-p", "--print"].contains(flag)
        || (self == .agy
          && (flag.hasPrefix("-p=") || flag == "--prompt" || flag.hasPrefix("--print=")
            || flag.hasPrefix("--prompt=")))
      {
        return true
      }
      if [
        "--model", "-m", "--cd", "-C", "--config", "-c", "--profile", "--agent", "--effort",
        "--output-format", "--input-format", "--settings", "--sandbox", "--add-dir", "--enable",
        "--disable", "--session-id", "--name", "--conversation", "--project", "--system-prompt",
        "--append-system-prompt",
      ].contains(flag) && !(self != .codex && flag == "-c")
        && !(self == .agy && flag == "--sandbox")
      {
        i += 1
      }
    }
    return false
  }
}
func projectPath(_ path: String) -> String {
  if path.isEmpty { return "" }
  var url = URL(fileURLWithPath: path)
  while url.path.count > 1 {
    if fm.fileExists(atPath: url.appendingPathComponent(".git").path) { return url.path }
    url.deleteLastPathComponent()
  }
  return path
}
extension Run {
  var engine: Provider { provider ?? .claude }
  var projectKey: String { project ?? path }
  var group: String { thread ?? origin ?? "" }
  var evidence: String {
    if let attribution { return attribution }
    return tracked
      ? (thread == nil ? "Launcher · No thread ID" : "Launcher · Captured thread ID")
      : (thread == nil ? "Discovered · Unknown origin" : "Discovered · Inferred from folder")
  }
  func matches(_ provider: String, _ folder: String, _ conversation: String) -> Bool {
    (provider.isEmpty || engine.rawValue == provider) && (folder.isEmpty || projectKey == folder)
      && (conversation.isEmpty || (group.isEmpty ? "_unknown" : group) == conversation)
  }
}
func groupName(_ key: String, _ titles: [String: String]) -> String {
  if key.isEmpty { return "Unknown origin" }
  if valid(key) != nil { return titles[key] ?? "Codex · " + key.prefix(8) }
  let bits = key.components(separatedBy: ":")
  return bits.count == 2 ? bits[0] + " · " + bits[1].prefix(8) : key
}

struct ProcessRef {
  let pid: Int32
  var info: proc_bsdinfo {
    var b = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &b, size) != size { return proc_bsdinfo() }
    return b
  }
  var binary: String {
    var buffer = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &buffer, 4096) > 0 else { return "" }
    return (String(cString: buffer) as NSString).lastPathComponent.lowercased()
  }
  var name: String {
    var buffer = [CChar](repeating: 0, count: 64)
    guard proc_name(pid, &buffer, 64) > 0 else { return "" }
    return String(cString: buffer).lowercased()
  }
  var cwd: String {
    var v = proc_vnodepathinfo()
    let n = Int32(MemoryLayout.size(ofValue: v))
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &v, n) == n else { return "" }
    return withUnsafeBytes(of: v.pvi_cdir.vip_path) {
      String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
  }
  // Limit argument inspection to the three CLI executables. Do not parse the environment.
  func mode(_ provider: Provider) -> Bool {
    var mib = [CTL_KERN, KERN_PROCARGS2, pid]
    var n = 0
    guard sysctl(&mib, 3, nil, &n, nil, 0) == 0, n > 4, n <= 4_194_304 else { return false }
    var data = [UInt8](repeating: 0, count: n)
    guard sysctl(&mib, 3, &data, &n, nil, 0) == 0, n > 4 else { return false }
    let count = Int(data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
    guard count > 1, count < 65536, let end = data[4..<n].firstIndex(of: 0) else { return false }
    var pos = end
    while pos < n && data[pos] == 0 { pos += 1 }
    var args = [String]()
    for i in 0..<count {
      guard pos < n, let stop = data[pos..<n].firstIndex(of: 0) else { return false }
      if i > 0 {
        // Retain only option names and subcommands, never actual prompt arguments.
        let part = data[pos..<stop]
        if part.first == 45 {
          let key = part.prefix(while: { $0 != 61 })
          args.append(
            String(decoding: key.prefix(40), as: UTF8.self) + (key.count < part.count ? "=" : ""))
        } else {
          args.append(
            part.elementsEqual("exec".utf8) ? "exec" : part.elementsEqual("e".utf8) ? "e" : "")
        }
      }
      pos = stop + 1
    }
    return provider.headless(args)
  }
  func ancestors() -> [Int32] {
    var list = [Int32]()
    var current = pid
    for _ in 0..<32 {
      let p = ProcessRef(pid: current).info
      guard p.pbi_uid == getuid(), p.pbi_ppid > 1 else { break }
      current = Int32(p.pbi_ppid)
      if list.contains(current) { break }
      list.append(current)
    }
    return list
  }
}
func detectedProcesses() -> [Int32: Provider] {
  var pids = [Int32](repeating: 0, count: max(4096, Int(proc_listallpids(nil, 0)) + 512))
  let size = Int32(pids.count * 4)
  let n = proc_listallpids(&pids, size)
  var found = [Int32: Provider]()
  for pid in pids.prefix(max(0, Int(n))) where pid > 1 {
    let ref = ProcessRef(pid: pid)
    let name = ref.name
    guard let kind = Provider.named(name) ?? (name.first?.isNumber == true ? Provider.claude : nil),
      processStart(pid) != nil
    else { continue }
    let binary = ref.binary
    guard
      binary == kind.binary
        || (kind == .claude
          && binary
            == URL(fileURLWithPath: home.path + "/.local/bin/claude").resolvingSymlinksInPath()
            .lastPathComponent)
    else { continue }
    if ref.mode(kind) { found[pid] = kind }
  }
  return found
}
func claudeParent(_ pid: Int32) -> String? {
  guard let data = try? Data(contentsOf: sessions.appendingPathComponent("\(pid).json")),
    let session = try? JSONDecoder().decode(Session.self, from: data), session.pid == pid,
    let birth = processStart(pid), birth <= session.startedAt / 1000 + 1
  else { return nil }
  return valid(session.sessionId)
}
func resolveParent(_ run: inout Run, _ saved: [Run], _ ancestors: [Int32]) {
  for pid in ancestors {
    if let parent = saved.first(where: {
      $0.pid == pid && $0.live && $0.childID == nil && processStart(pid) == $0.birth
    }) {
      run.parentID = parent.id
      run.parentLabel = parent.label
      let captured = run.tracked && run.thread != nil
      if !captured {
        run.thread = parent.thread
        run.origin =
          parent.origin
          ?? (parent.thread == nil ? parent.engine.rawValue + " job:" + parent.id : nil)
      }
      run.attribution =
        captured
        ? "Captured thread · Parent process"
        : "Parent process · " + String(parent.evidence.suffix(70))
      return
    }
    if let sid = claudeParent(pid) {
      run.origin = "Claude:" + sid
      run.thread = nil
      run.attribution = "Claude session · Parent process"
      return
    }
    let name = ProcessRef(pid: pid).name
    if name == "agy" || name == "codex" || name == "claude" {
      if run.thread == nil && run.origin == nil {
        run.origin = (Provider.named(name)?.rawValue ?? name) + " process:" + String(pid)
        run.attribution = "Parent process · Conversation unknown"
      }
      return
    }
    if ["terminal", "iterm2", "wezterm-gui", "ghostty"].contains(name) && run.thread == nil
      && run.origin == nil
    {
      run.origin = "Terminal"
      run.attribution = "Terminal ancestry"
      return
    }
  }
}

// Optional, version-dependent local metadata. Never query transcripts or previews.
func antigravityChildren(_ file: URL, now: Double, keepOlder: Bool = false) -> [Run] {
  guard fm.fileExists(atPath: file.path) else { return [] }
  var db: OpaquePointer?
  let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
  // SQLite may require write access for WAL sidecars even with a read-only handle.
  // Use a snapshot only when the database is closed and has no WAL.
  let wal =
    fm.fileExists(atPath: file.path + "-wal") || fm.fileExists(atPath: file.path + "-journal")
  let uri = wal ? file.path : file.absoluteString + "?immutable=1"
  defer { sqlite3_close(db) }
  guard sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK else { return [] }
  let extended =
    sqlite3_table_column_metadata(
      db, nil, "conversation_summaries", "spawner_conversation_id", nil, nil, nil, nil, nil)
    == SQLITE_OK
  let relation =
    extended
    ? "COALESCE(NULLIF(c.parent_conversation_id,''),c.spawner_conversation_id)"
    : "c.parent_conversation_id"
  let hasBusyFlag =
    sqlite3_table_column_metadata(
      db, nil, "conversation_summaries", "not_fully_idle", nil, nil, nil, nil, nil) == SQLITE_OK
  let sql = """
    SELECT c.conversation_id,\(relation),c.agent_name,c.status,
      CAST(strftime('%s',c.last_modified_time) AS INTEGER),c.killed,c.workspace_uris,
      CAST(strftime('%s',c.last_user_input_time) AS INTEGER),p.status,p.killed,\(hasBusyFlag ? "p.not_fully_idle":"0")
    FROM conversation_summaries c JOIN conversation_summaries p ON p.conversation_id=\(relation)
    WHERE (c.nesting_depth>0 OR \(extended ? "c.spawner_conversation_id<>''" : "0")) AND \(relation)<>'' AND (CAST(strftime('%s',c.last_modified_time) AS INTEGER) >= ? OR c.status='CASCADE_RUN_STATUS_RUNNING')
    """
  var stmt: OpaquePointer?
  guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
  defer { sqlite3_finalize(stmt) }
  sqlite3_bind_int64(stmt, 1, Int64(keepOlder ? 0 : now - 604800))
  func col(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
  var output = [Run]()
  while sqlite3_step(stmt) == SQLITE_ROW {
    guard let id = valid(col(0)), let parent = valid(col(1)), id != parent else { continue }
    var updated = Double(sqlite3_column_int64(stmt, 4))
    // CLI 1.6 can leave the child timestamp at year one until the conversation ends.
    // Use only file metadata from that exact child's DB and WAL, never the parent's time.
    if updated <= 0 && col(3) == "CASCADE_RUN_STATUS_RUNNING" {
      let folder = file.deletingLastPathComponent().appendingPathComponent("conversations")
      updated =
        [".db", ".db-wal"].compactMap { suffix -> Double? in
          let url = folder.appendingPathComponent(id + suffix)
          return (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate?.timeIntervalSince1970
        }.max() ?? 0
    }
    guard updated > 0 && (keepOlder || now - updated <= 604800) else { continue }
    let input = Double(sqlite3_column_int64(stmt, 7))
    let start = input > 0 && input <= updated && updated - input < 86400 ? input : updated
    let killed = sqlite3_column_int(stmt, 5) != 0
    let running =
      col(3) == "CASCADE_RUN_STATUS_RUNNING" && !killed && now - updated < 300 && updated <= now + 5
      && (col(8) != "CASCADE_RUN_STATUS_IDLE" || sqlite3_column_int(stmt, 10) != 0)
      && sqlite3_column_int(stmt, 9) == 0
    let paths = (try? JSONDecoder().decode([String].self, from: Data(col(6).utf8))) ?? []
    let path = paths.compactMap { URL(string: $0) }.first(where: { $0.isFileURL })?.path ?? ""
    let name = String(col(2).prefix(80))
    var r = Run(
      id: id, pid: 0, birth: 0, start: start, label: name.isEmpty ? "Antigravity subagent" : name,
      path: path, tracked: false, end: running ? nil : updated,
      state: running
        ? "Busy"
        : (killed ? "Stopped" : (col(3) == "CASCADE_RUN_STATUS_IDLE" ? "Idle" : "Last seen")))
    r.provider = .agy
    r.origin = "Antigravity:" + parent
    r.childID = id
    r.attribution = "Antigravity parent ID · Activity estimated"
    r.project = projectPath(path)
    output.append(r)
  }
  return output
}
func nativeChildren(_ now: Double) -> [Run] {
  var seen = Set<String>()
  return ["antigravity", "antigravity-cli"].flatMap {
    antigravityChildren(
      home.appendingPathComponent(".gemini/" + $0 + "/conversation_summaries.db"), now: now)
  }.sorted { ($0.end ?? now) > ($1.end ?? now) }.filter { seen.insert($0.id).inserted }
}

struct ClaudeEvent: Decodable {
  let session_id: String, agent_id: String, hook_event_name: String
  let agent_type: String?, cwd: String?
}
func hook(_ event: ClaudeEvent, dir: URL = directory, parent: Int32? = nil) throws {
  guard let sid = valid(event.session_id), !event.agent_id.isEmpty, event.agent_id.count <= 128
  else { return }
  let stored = try records(dir)
  let now = Date().timeIntervalSince1970
  let key = "Claude:" + sid
  if var old = stored.first(where: { $0.childID == event.agent_id && $0.origin == key }) {
    if event.hook_event_name == "SubagentStop" && old.live {
      old.end = now
      try old.save(dir)
    }
    return
  }
  guard event.hook_event_name == "SubagentStart",
    let pid = parent
      ?? ProcessRef(pid: getpid()).ancestors().first(where: {
        claudeParent($0) == sid || ProcessRef(pid: $0).binary == "claude"
      }), let birth = processStart(pid)
  else { return }
  let path = event.cwd ?? ""
  var r = Run(
    pid: pid, birth: birth, start: now, label: String((event.agent_type ?? "Subagent").prefix(100)),
    path: path, tracked: true)
  r.provider = .claude
  r.childID = event.agent_id
  r.origin = key
  r.attribution = "Claude hook · Parent session ID"
  r.project = projectPath(path)
  if let p = stored.first(where: {
    $0.live && $0.pid == pid && $0.birth == birth && $0.childID == nil
  }) {
    r.parentID = p.id
    r.parentLabel = p.label
    r.thread = p.thread
  }
  try r.save(dir)
}

private struct AntigravityEvent: Decodable {
  struct Step: Decodable {
    struct Info: Decodable {
      struct Child: Decodable { let conversation_id: String }
      let subagents: [Child]
    }
    let conversation_id: String
    let subagent_info: Info?
  }
  let event: String
  let conversation_id: String?
  let step_update: Step?
}
struct EventLines {
  private var pending = Data()
  private var discard = false
  mutating func consume(_ bytes: Data, run: inout Run) -> Bool {
    var changed = false
    var rest = bytes[...]
    while !rest.isEmpty {
      let end = rest.firstIndex(of: 10) ?? rest.endIndex
      if pending.count + end - rest.startIndex > 262144 {
        discard = true
        pending.removeAll()
      }
      if !discard { pending.append(rest[..<end]) }
      if end == rest.endIndex { break }
      rest = rest[(end + 1)...]
      defer {
        pending.removeAll()
        discard = false
      }
      guard !discard, let e = try? JSONDecoder().decode(AntigravityEvent.self, from: pending) else {
        continue
      }
      if e.event == "init", run.nativeSession == nil, let sid = valid(e.conversation_id) {
        run.nativeSession = sid
        changed = true
      }
      if e.event == "step_update", let step = e.step_update, let sid = run.nativeSession,
        valid(step.conversation_id) == sid
      {
        for child in step.subagent_info?.subagents ?? [] {
          if let id = valid(child.conversation_id), id != sid,
            run.nativeChildIDs?.contains(id) != true
          {
            run.nativeChildIDs = (run.nativeChildIDs ?? []) + [id]
            changed = true
          }
        }
      }
    }
    return changed
  }
}
func linkChild(_ child: Run, to rows: [Run]) -> Run {
  guard let id = child.childID, let origin = child.origin else { return child }
  let candidates = rows.filter { r in
    r.engine == .agy && r.tracked && r.nativeChildIDs?.contains(id) == true
      && r.nativeSession.map { "Antigravity:" + $0 == origin } == true
  }
  guard candidates.count == 1, let parent = candidates.first else { return child }
  var result = child
  result.parentID = parent.id
  result.parentLabel = parent.label
  result.thread = parent.thread
  result.attribution = "Antigravity parent ID · Matched CLI event"
  return result
}
