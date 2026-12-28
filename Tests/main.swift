import Foundation
import SQLite3

let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let registry = tmp.appendingPathComponent("Runs")
let source = tmp.appendingPathComponent("sessions")
try fm.createDirectory(at: source, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tmp) }
let pid = getpid()
let birth = processStart(pid)!
let now = Date().timeIntervalSince1970
let id = UUID().uuidString.lowercased()
let path = codex.appendingPathComponent("visualizations/2026/01/01/" + id + "/job").path
precondition(infer(path) == id && infer("/tmp/" + id) == nil)
func write(_ type: String) throws {
  let row: [String: Any] = [
    "pid": pid, "cwd": path, "startedAt": now * 1000, "entrypoint": type, "status": "busy",
  ]
  try JSONSerialization.data(withJSONObject: row).write(
    to: source.appendingPathComponent("\(pid).json"))
}
func list() -> [Run] { try! scan(registry, source) }
try write("claude-desktop")
precondition(list().isEmpty)
try write("sdk-cli")
let inferred = list()
precondition(inferred.count == 1 && inferred[0].thread == id && !inferred[0].tracked)
var r = Run(
  pid: pid, birth: birth, start: now, thread: UUID().uuidString, label: "Test", path: path,
  tracked: true)
try r.save(registry)
precondition(
  list().count == 1 && list().first?.thread == r.thread && list().first?.status == "Busy")
try fm.removeItem(at: source.appendingPathComponent("\(pid).json"))
r.birth -= 1000
try r.save(registry)
precondition(list()[0].status == "Ended")
r.end = now
r.code = 1
try r.save(registry)
precondition(list()[0].status == "Exit 1")
r.code = 0
try r.save(registry)
precondition(list()[0].status == "Completed")
r.end = now - 8 * 86400
try r.save(registry)
precondition(list().isEmpty)
print(
  "PASS · attribution, desktop exclusion, deduplication, PID reuse, success, failure and retention")

precondition(Provider.codex.headless(["-C", "/tmp", "exec", "-"]))
precondition(Provider.codex.headless(["e", "task"]))
precondition(!Provider.codex.headless(["app-server", "exec"]))
precondition(!Provider.codex.headless(["-p", "example"]))
precondition(Provider.agy.headless(["--print=sample"]))
precondition(Provider.agy.headless(["-p=sample"]))
precondition(!Provider.agy.headless(["--prompt-interactive", "example"]))
precondition(!Provider.claude.headless(["--model", "-p"]))
precondition(Provider.claude.headless(["--print"]))
let other = UUID().uuidString.lowercased()
let parent = Run(
  pid: pid, birth: birth, start: now, thread: id, label: "Parent", path: path, tracked: true)
try parent.save(registry)
var nested = Run(
  pid: pid, birth: birth, start: now, label: "Nested", path: path, tracked: true, provider: .codex)
resolveParent(&nested, [parent], [pid])
precondition(
  nested.parentID == parent.id && nested.group == id && nested.matches("Codex", path, id))
precondition(
  !nested.matches("Claude", path, id) && !nested.matches("", path, other)
    && !nested.matches("", "other", ""))
func emit(_ event: String) throws {
  try hook(
    ClaudeEvent(
      session_id: other, agent_id: "child", hook_event_name: event, agent_type: "Explore", cwd: path
    ), dir: registry, parent: pid)
}
try emit("SubagentStart")
try emit("SubagentStart")
precondition(
  list().count == 2
    && list().filter { $0.live && $0.childID == "child" && $0.thread == id }.count == 1)
try emit("SubagentStop")
precondition(list().filter { $0.live }.count == 1)
let dbPath = tmp.appendingPathComponent("test.db")
var db: OpaquePointer?
precondition(sqlite3_open(dbPath.path, &db) == SQLITE_OK)
func query(_ sql: String) { precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK) }
query(
  """
  CREATE TABLE conversation_summaries (conversation_id TEXT, parent_conversation_id TEXT, agent_name TEXT, status TEXT,last_modified_time TEXT,killed INT,workspace_uris TEXT,last_user_input_time TEXT,nesting_depth INT);
  INSERT INTO conversation_summaries VALUES ('\(id)','','root','CASCADE_RUN_STATUS_RUNNING',datetime('now'),0,'[]',datetime('now'),0);
  INSERT INTO conversation_summaries VALUES ('\(other)','\(id)','Agent','CASCADE_RUN_STATUS_RUNNING',datetime('now'),0,'[]',datetime('now'),1);
  """)
func native(_ offset: Double = 0) -> [Run] { antigravityChildren(dbPath, now: now + offset) }
precondition(native().count == 1 && native()[0].live && native()[0].origin == "Antigravity:" + id)
precondition(!native(310)[0].live && native(604900).isEmpty)
query(
  "ALTER TABLE conversation_summaries ADD COLUMN spawner_conversation_id TEXT; UPDATE conversation_summaries SET spawner_conversation_id=parent_conversation_id,parent_conversation_id='',nesting_depth=0;"
)
precondition(native().first?.live == true)
query(
  "UPDATE conversation_summaries SET status='CASCADE_RUN_STATUS_IDLE' WHERE conversation_id='\(id)'"
)
precondition(!native()[0].live)
query("UPDATE conversation_summaries SET killed=1 WHERE conversation_id='\(other)'")
precondition(native()[0].status == "Stopped")
sqlite3_close(db)
print(
  "PASS · CLI classification, nested attribution, filters, Claude hook lifecycle and Antigravity parent, spawner, idle, stale and killed records"
)
let cliDB = tmp.appendingPathComponent("cli.db")
precondition(sqlite3_open(cliDB.path, &db) == SQLITE_OK)
query(
  """
  CREATE TABLE conversation_summaries (conversation_id TEXT, parent_conversation_id TEXT,agent_name TEXT,status TEXT,last_modified_time TEXT,killed INT,workspace_uris TEXT,last_user_input_time TEXT,nesting_depth INT,not_fully_idle INT);
  INSERT INTO conversation_summaries VALUES ('\(id)','','root','CASCADE_RUN_STATUS_IDLE',datetime('now'),0,'[]',datetime('now'),0,1);
  INSERT INTO conversation_summaries VALUES ('\(other)','\(id)','self','CASCADE_RUN_STATUS_RUNNING','0001-01-01 00:00:00+00:00',0,'[]','0001-01-01 00:00:00+00:00',1,1);
  """)
let childFolder = tmp.appendingPathComponent("conversations")
try fm.createDirectory(at: childFolder, withIntermediateDirectories: true)
precondition(antigravityChildren(cliDB, now: now).isEmpty)
try Data().write(to: childFolder.appendingPathComponent(other + ".db-wal"))
let agChild = antigravityChildren(cliDB, now: now)[0]
precondition(agChild.live && !antigravityChildren(cliDB, now: now + 330)[0].live)
query("UPDATE conversation_summaries SET not_fully_idle=0")
precondition(!antigravityChildren(cliDB, now: now)[0].live)
sqlite3_close(db)
var parser = EventLines()
var agParent = parent
agParent.provider = .agy
let lines = """
  {"event":"init","conversation_id":"\(id)"}
  {"event":"step_update","step_update":{"conversation_id":"\(id)","subagent_info":{"subagents":[{"conversation_id":"\(other)","initial_prompt":"DO_NOT_SAVE"}]}}}
  """ + "\n"
for byte in lines.utf8 { _ = parser.consume(Data([byte]), run: &agParent) }
precondition(agParent.nativeChildIDs == [other] && agParent.nativeSession == id)
let registered = linkChild(agChild, to: [agParent])
precondition(registered.parentID == agParent.id && registered.thread == agParent.thread)
precondition(linkChild(agChild, to: [agParent, agParent]).thread == nil)
let encoded = try JSONEncoder().encode(agParent)
precondition(!String(decoding: encoded, as: UTF8.self).contains("DO_NOT_SAVE"))
print(
  "PASS · waiting parent, sentinel child timestamp, WAL freshness, split events and strict ID matching"
)

let baseline = Ticks(user: 0, system: 0, idle: 0, nice: 0)
precondition(baseline.percent(since: baseline) == nil)
precondition(Ticks(user: 10, system: 20, idle: 60, nice: 10).percent(since: baseline) == 40)
precondition(Ticks(user: 0, system: 0, idle: 50, nice: 0).percent(since: baseline) == 0)
precondition(Ticks(user: 0, system: 20, idle: 0, nice: 0).percent(since: baseline) == 100)
precondition(
  Ticks(user: 0, system: 0, idle: 1, nice: 0).percent(
    since: Ticks(user: UInt32.max, system: 0, idle: 0, nice: 0)) == 50)
precondition(
  [1, 2, 4, 0, 99].map { Pressure(level: $0) } == [
    .normal, .warning, .critical, .unknown, .unknown,
  ])
var sampler = HealthSampler()
let first = Date()
precondition(sampler.sample(at: first, ticks: baseline, pressure: .warning).cpu == nil)
for n in 1...25 {
  let t = UInt32(n)
  let sample = sampler.sample(
    at: first.addingTimeInterval(Double(n * 3)),
    ticks: Ticks(user: t, system: t, idle: t * 2, nice: 0), pressure: .critical)
  precondition(
    sample.cpu == 50 && sample.samples.count == min(n, 20) && sample.pressure == .critical)
}
precondition(
  sampler.sample(at: first.addingTimeInterval(110), ticks: baseline, pressure: .normal).samples
    .isEmpty)
precondition(
  sampler.sample(at: first.addingTimeInterval(113), ticks: nil, pressure: .unknown).percent == "—")
print(
  "PASS · normalized CPU, wraparound, pressure levels, history limit, sleep and missing readings")

do {
  let a = Device(id: "first", name: "First", ip: "100.64.0.1")
  let b = Device(id: "second", name: "Second", ip: "100.127.255.1")
  let pair = Pairing(local: a, peers: [b])
  precondition(a.validDevice && b.validDevice)
  precondition(!Device(id: "../bad", name: "x", ip: "100.64.0.1").validDevice)
  precondition(!Device(id: "peer", name: "x", ip: "100.128.0.1").validDevice)
  precondition(
    !Device(id: "peer", name: "x", ip: "100.64.0.1", alias: "-oProxyCommand").validDevice)
  precondition(pair.accepts(b, connection: "100.127.255.1 2413 100.64.0.1 22"))
  precondition(!pair.accepts(b, connection: "192.168.1.1 2413 100.64.0.1 22"))
  let thread = UUID().uuidString.lowercased()
  var first = Run(
    pid: 12, birth: 1, start: 1, thread: thread, label: "Review", path: "/private/secret/repo",
    model: "secret", report: "secret", tracked: true)
  first.provider = .codex
  var child = Run(
    pid: 13, birth: 2, start: 2, thread: thread, label: "secret", path: "/private/secret/repo",
    tracked: false)
  child.parentID = first.id
  child.childID = "secret"
  var done = first
  done.id = UUID().uuidString
  done.end = 5
  let h = Health(cpu: 95, pressure: .critical, samples: [89, 95])
  let s = Snapshot(b, h, [first, child, done], at: 10)
  let bytes = try JSONEncoder().encode(s)
  precondition(!String(decoding: bytes, as: UTF8.self).contains("secret"))
  precondition(Snapshot.decode(bytes, a) == nil && Snapshot.decode(bytes, b) != nil)
  let shared = s.rows(b, at: 12)
  precondition(
    shared.count == 3 && shared[1].parentLabel == "Review" && shared[1].group == thread
      && shared[1].path.isEmpty && shared[0].id != first.id)
  precondition(s.rows(b, at: 27).count == 1 && s.rows(b, at: 604810).isEmpty)
  precondition(Snapshot.decode(Data(repeating: 1, count: 1_048_577), b) == nil)
  var state = AlertState()
  let rule = AlertPolicy(cpu: true, memory: true, offline: true, threshold: 90, seconds: 15)
  precondition(state.check(h, rule, 0) == ["Critical memory pressure"])
  precondition(state.check(h, rule, 14).isEmpty)
  precondition(state.check(h, rule, 15).count == 1 && state.check(h, rule, 20).isEmpty)
  precondition(
    state.check(nil, rule, 30).isEmpty && state.check(nil, rule, 60) == ["Connection lost"])
  precondition(state.check(h, rule, 65) == ["Back online"])
  precondition(state.check(Health(cpu: 80, pressure: .normal), rule, 66).isEmpty)
  precondition(state.check(h, rule, 67).count == 1 && state.check(h, rule, 100).isEmpty)
  precondition(state.check(h, rule, 115).count == 1)
  var quiet = AlertState()
  precondition(quiet.check(h, AlertPolicy(), 0).isEmpty)
  print(
    "PASS · peer identities, frame bounds, redaction, lineage, offline expiry, alert delay, recovery and deduplication"
  )
}
