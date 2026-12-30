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
  // An old snapshot has no name. Successive frames can rename a Mac without re-pairing.
  precondition(Snapshot.decode(bytes, b)?.computerName == nil)
  var named = s
  for label in ["First name", "Alex’s 14-inch MacBook Pro", "書斎"] {
    named.computerName = label
    let frame = Snapshot.decode(try JSONEncoder().encode(named), b)!
    let display = b.displaying(frame.computerName)
    precondition(display.name == label && display.id == b.id && display.ip == b.ip)
    let renamed = frame.rows(b, at: 12)
    precondition(renamed.map(\.id) == s.rows(b, at: 12).map(\.id))
    precondition(renamed[0].evidence.hasPrefix(label))
  }
  precondition(b.name == "Second" && pair.peers[0] == b)
  for bad in [nil, "", "  ", "a\nb", "bad\u{202E}name", String(repeating: "x", count: 1025)] {
    precondition(b.displaying(bad) == b)
  }
  precondition(b.displaying(String(repeating: "é", count: 60)).name.count == 48)
  var fixed = b
  fixed.followComputerName = false
  precondition(fixed.displaying("Changed") == fixed)
  print("Computer names: legacy, rename, stable IDs, Unicode, validation and fixed labels passed")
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

do {
  let q = Budget(
    provider: .codex, account: "one", window: "Weekly", left: 24, reset: 10000, sampled: 300)
  let old = Budget(
    provider: .codex, account: "one", window: "Weekly", left: 46, reset: 10001, sampled: 200)
  let low = Budget(
    provider: .codex, account: "one", window: "Weekly", left: 8, reset: 10000, sampled: 400)
  let other = Budget(
    provider: .codex, account: "two", window: "Weekly", left: 76, reset: 10000, sampled: 300)
  let m = Measure(provider: .claude, model: "example", count: 1, tokens: 42)
  let merged = UsageReport.merge(
    [
      UsageReport(day: 0, asOf: 300, budgets: [q], counts: [m]),
      UsageReport(day: 0, asOf: 200, budgets: [old, other], counts: [m]),
    ], day: 0, now: 350)
  precondition(
    merged.budgets.count == 2 && merged.budgets.contains(q) && merged.counts.first?.tokens == 84)
  precondition(UsageReport.merge([merged], day: 1, now: 12000).budgets.isEmpty)
  precondition(UsageReport.merge([merged], day: 1, now: 12000).counts.isEmpty)
  var log = ThresholdLog()
  precondition(log.check(old, levels: [50, 25, 10], now: 201) == 50)
  precondition(log.check(q, levels: [50, 25, 10], now: 301) == 25)
  precondition(log.check(q, levels: [50, 25, 10], now: 302) == nil)
  precondition(log.check(low, levels: [50, 25, 10], now: 401) == 10)
  precondition(log.check(other, levels: [50], now: 402) == nil)
  var stale = ThresholdLog()
  precondition(stale.check(q, levels: [50, 25], now: 1500) == nil)
  let renewal = Budget(
    provider: .codex, account: "one", window: "Weekly", left: 9, reset: 20000, sampled: 11000)
  precondition(log.check(renewal, levels: [50, 25, 10], now: 11001) == 10)
  precondition(log.check(renewal, levels: [50, 25, 10], now: 11002) == nil)
  let sample = Data(
    #"{"result":{"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":34,"windowDurationMins":300,"resetsAt":5000}}},"accountId":"private-address"}}"#
      .utf8)
  let c = QuotaReader.codexLimits(sample, device: "test", now: 10)
  precondition(c.first?.left == 66 && c.first?.window == "5 hours")
  let raw = try JSONEncoder().encode(c)
  precondition(!String(decoding: raw, as: UTF8.self).contains("private-address"))
  let a = QuotaReader.agyLimits(
    Data(#"{"response":"Gemini Models\tWeekly Limit Remaining\t93%\t2027-01-01T07:33:44Z"}"#.utf8),
    device: "example", now: 10)
  precondition(a.first?.left == 93)
  let cl = QuotaReader.claudeLimits(
    Data(
      #"{"cachedUsageUtilization":{"fetchedAtMs":3000,"utilization":{"five_hour":{"utilization":88,"resets_at":"2027-01-01T07:33:44Z"}}}}"#
        .utf8), device: "example")
  precondition(cl.first?.left == 12 && cl.first?.sampled == 3)
  let counter = UsageCounter()
  var cursor = UsageCounter.Cursor()
  for _ in 0..<2 {
    counter.consume(
      Data(
        #"{"type":"assistant","timestamp":"2026-12-01T10:00:00.000Z","message":{"model":"example","id":"same","usage":{"input_tokens":2,"cache_read_input_tokens":5,"cache_creation_input_tokens":11,"output_tokens":3}}}"#
          .utf8), claude: true, c: &cursor)
    counter.consume(
      Data(
        #"{"timestamp":"2026-12-01T10:00:00.000Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":17},"last_token_usage":{"total_tokens":9}}}}"#
          .utf8), claude: false, c: &cursor)
  }
  precondition(
    counter.totals.count == 2 && counter.totals.values.map { $0.tokens }.sorted() == [9, 21])
  print(
    "PASS · usage readers, token accounting, shared subscriptions, stale data, 50/25/10 alerts, renewal and privacy"
  )
}

do {
  let data = Data(
    #"{"cachedUsageUtilization":{"fetchedAtMs":5000,"utilization":{"seven_day":{"utilization":79,"resets_at":"2027-01-01T07:33:44Z"},"limits":[{"kind":"weekly_all","percent":80,"resets_at":"2027-01-01T07:33:44Z"},{"kind":"weekly_scoped","percent":41,"resets_at":"2027-01-01T07:33:44Z","scope":{"model":{"display_name":"Fable"}}}]}}}"#
      .utf8)
  let limits = QuotaReader.claudeLimits(data, device: "example")
  precondition(
    limits.count == 2 && limits.first { $0.window == "Weekly · Fable" }?.left == 59
      && limits.first { $0.window == "Weekly" }?.left == 20)
  print("PASS · Claude scoped model quota and overall weekly limit are distinct")
}

do {
  let sample = """
    {"type":"assistant","usage_report":{"session":{"total_cost_usd":0,"total_api_duration_ms":0,"model_usage":{}},"rate_limits":{"limits":[{"percent":20,"resets_at":"2027-01-01T00:00:00Z"}]}}}
    {"type":"result","subtype":"success","is_error":false,"num_turns":0,"total_cost_usd":0,"duration_api_ms":0,"modelUsage":{},"usage":{"input_tokens":0,"output_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}
    """
  precondition(ClaudeRefresh.validate(Data(sample.utf8)) == .verified)
  let reply = Data(sample.utf8)
  let delayed = ClaudeRefresh.complete(reply, timedOut: true) { true }
  precondition(delayed.0 == .verified && delayed.1 == .delayedExit)
  precondition(ClaudeRefresh.complete(reply, timedOut: true) { false }.0 == .unavailable)
  let partial = Data(sample.prefix { $0 != "\n" }.utf8)
  precondition(ClaudeRefresh.complete(partial, timedOut: true) { true }.0 == .unsafe)
  let charged = Data(sample.replacingOccurrences(of: "input_tokens\":0", with: "input_tokens\":1").utf8)
  precondition(ClaudeRefresh.complete(charged, timedOut: true) { true }.0 == .unsafe)
  let fixture = tmp.appendingPathComponent("quota-test")
  let bin = fixture.appendingPathComponent(".local/bin")
  try fm.createDirectory(at: bin, withIntermediateDirectories: true)
  let launcher = bin.appendingPathComponent("agentlineage")
  let calls = fixture.appendingPathComponent("requests")
  let mode = fixture.appendingPathComponent("mode")
  let script = #"""
    #!/bin/sh
    read -r request
    if [ "$(cat mode)" = "preflight" ]; then exec /bin/sleep 5; fi
    id=$(echo "$request" | /usr/bin/sed -E 's/.*"request_id":"([^"]+)".*/\1/')
    printf '%s\n' '{"type":"control_response","response":{"request_id":"'"$id"'","subtype":"success","response":{"claude_code_version":"2.1.358","commands":[{"name":"usage"}]}}}'
    read -r input || exit 1
    echo "$input" >> requests
    if [ "$(cat mode)" = "complete" ]; then
      cat reply
    fi
    exec /bin/sleep 5
    """#
  try Data(script.utf8).write(to: launcher)
  try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: launcher.path)
  try reply.write(to: fixture.appendingPathComponent("reply"))
  let binary = ClaudeBinary(launcher)!
  var state = ClaudeSchedule()
  func attempt(_ name: String) throws -> ClaudeCheck {
    try Data(name.utf8).write(to: mode)
    return ClaudeRefresh.check(binary, schedule: state, base: fixture, timeout: 1.5)
  }
  let before = try attempt("preflight")
  precondition(before.outcome == .unavailable && before.diagnostic == .initializationTimeout)
  precondition(!fm.fileExists(atPath: calls.path))
  _ = state.finish(before, now: now)
  precondition(state.needsCheck(binary.identity, now: now + 300, opened: false))
  let quota = """
    {"cachedUsageUtilization":{"fetchedAtMs":\(Date().timeIntervalSince1970 * 1000),"utilization":{"five_hour":{"utilization":20,"resets_at":"2099-01-01T00:00:00Z"}}}}
    """
  try Data(quota.utf8).write(to: fixture.appendingPathComponent(".claude.json"))
  let recovered = try attempt("complete")
  precondition(recovered.outcome == .verified && recovered.diagnostic == .delayedExit)
  _ = state.finish(recovered, now: now + 300)
  let interrupted = try attempt("partial")
  precondition(interrupted.outcome == .unsafe && interrupted.diagnostic == .incompleteReply)
  _ = state.finish(interrupted, now: now + 600)
  let restoredState = try JSONDecoder().decode(ClaudeSchedule.self, from: JSONEncoder().encode(state))
  precondition(!restoredState.needsCheck(binary.identity, now: now + 86400, opened: true))
  precondition(!restoredState.allows("2.1.358"))
  let blocked = try attempt("complete")
  precondition(blocked.outcome == .unsafe)
  let requests = try String(contentsOf: calls, encoding: .utf8).split(separator: "\n")
  precondition(requests.count == 2 && requests.allSatisfy { $0.contains("/usage") })
  let cached = QuotaReader.claudeLimits(Data(quota.utf8), device: "local")
  precondition(cached.first?.left == 80 && cached.first?.fresh(now) == true)
  precondition(cached.first?.age(cached[0].sampled + 1300 * 60) == "Checked 21h 40m ago")
  var pending = ClaudeSchedule()
  _ = pending.finish(ClaudeCheck(identity: "fixture", version: "2.1.358",
    outcome: .unavailable, diagnostic: .cachePending), now: now)
  precondition(!pending.reconcileCache([], now: now))
  precondition(pending.reconcileCache(cached, now: now))
  precondition(pending.outcome == .verified && pending.verified == 1 && pending.retryAfter == 0)
  precondition(!state.reconcileCache(cached, now: now))
  precondition(state.blocked)
  let sourceMac = Device(id: "source", name: "Source", ip: "100.100.1.1")
  var packet = Snapshot(sourceMac, Health(cpu: 10, pressure: .normal, samples: []), [], at: now,
    usage: UsageReport(day: now, asOf: now, budgets: cached, counts: []))
  packet.claudeCacheOnly = true
  let received = Snapshot.decode(try JSONEncoder().encode(packet), sourceMac)
  precondition(received?.claudeCacheOnly == true && received?.usage?.budgets == cached)
  print("PASS · preflight retry, delayed exit, incomplete accounting, no replay, cache sharing and age")

  precondition(
    ClaudeRefresh.validate(
      Data(
        sample.replacingOccurrences(of: "\"input_tokens\":0", with: "\"input_tokens\":false").utf8))
      == .unsafe)
  for key in [
    "input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens",
    "num_turns", "duration_api_ms", "total_cost_usd", "total_api_duration_ms",
  ] {
    let changed = sample.replacingOccurrences(of: "\"" + key + "\":0", with: "\"" + key + "\":1")
    precondition(ClaudeRefresh.validate(Data(changed.utf8)) == .unsafe)
  }
  precondition(
    ClaudeRefresh.validate(
      Data(sample.replacingOccurrences(of: "modelUsage", with: "missing").utf8)) == .unsafe)
  precondition(
    ClaudeRefresh.validate(
      Data(sample.replacingOccurrences(of: "usage_report", with: "missing").utf8)) == .unsupported)
  var c = ClaudeSchedule()
  c.record(.verified, now: 5000)
  precondition(!c.due(now: 5119, opened: true) && c.due(now: 5120, opened: true))
  precondition(!c.due(now: 5299, opened: false) && c.due(now: 5300, opened: false))
  c.record(.unavailable, now: 5300)
  precondition(!c.due(now: 5500, opened: true) && c.due(now: 5600, opened: false))
  c.record(.unavailable, now: 5600)
  precondition(!c.due(now: 6199, opened: true) && c.due(now: 6200, opened: false))
  c.record(.unsafe, now: 6200)
  let restored = try JSONDecoder().decode(ClaudeSchedule.self, from: JSONEncoder().encode(c))
  precondition(!restored.due(now: 100000, opened: true))
  var job = Run(
    pid: 123, birth: 1, start: 1, label: ClaudeRefresh.prefix + UUID().uuidString, path: "",
    tracked: true)
  precondition(!ClaudeRefresh.visible(job))
  job.label = "Review"
  precondition(ClaudeRefresh.visible(job))
  print(
    "PASS · zero-token gate, missing usage, 5-minute schedule, stale tab refresh, backoff, safety stop, job filtering"
  )
}

do {
  func response(_ version: String, _ name: String, _ id: String = "request") -> ObjectMap {
    [
      "type": "control_response",
      "response": [
        "request_id": id, "subtype": "success",
        "response": ["claude_code_version": version, "commands": [["name": name]]],
      ],
    ]
  }
  precondition(
    ClaudeRefresh.handshake(response("2.2.0", "usage"), id: "request")?.supportsUsage == true)
  precondition(
    ClaudeRefresh.handshake(response("2.2.0", "usage-credits"), id: "request")?.supportsUsage
      == false)
  precondition(ClaudeRefresh.handshake(response("x", "usage"), id: "request") == nil)
  precondition(ClaudeRefresh.handshake(response("2.2.0", "usage", "other"), id: "request") == nil)
  precondition(!ClaudeRefresh.args.contains("/usage") && ClaudeRefresh.args.contains("--safe-mode"))
  precondition(ClaudeRefresh.validate(Data()) == .unsafe)
  var s = ClaudeSchedule()
  let ok = ClaudeCheck(identity: "binary1", version: "2.1.355", outcome: .verified)
  let bad = ClaudeCheck(identity: "binary2", version: "2.1.356", outcome: .unsafe)
  precondition(!s.finish(ok, now: 1000))
  precondition(!s.needsCheck("binary1", now: 1001, opened: false))
  precondition(s.needsCheck("binary2", now: 1001, opened: false))
  precondition(s.finish(bad, now: 1001))
  precondition(!s.finish(bad, now: 1002))
  precondition(!s.needsCheck("binary2", now: 9000, opened: true))
  let saved = try JSONEncoder().encode(s)
  s = try JSONDecoder().decode(ClaudeSchedule.self, from: saved)
  precondition(!s.allows("2.1.356") && s.allows("2.1.357"))
  precondition(s.needsCheck("binary3", now: 1003, opened: false))
  precondition(
    !s.finish(ClaudeCheck(identity: "binary3", version: "2.1.357", outcome: .verified), now: 1003))
  precondition(!s.allows("2.1.356") && s.history?.count == 3)
  let missing = ClaudeCheck(identity: "binary4", version: "2.1.359", outcome: .unsupported)
  precondition(s.finish(missing, now: 1004))
  precondition(!s.needsCheck("binary4", now: 10000, opened: false))
  let old = Data(
    #"{"failures":1,"verified":3,"outcome":"unsafe","lastAttempt":1,"lastVerified":0,"retryAfter":0}"#
      .utf8)
  var legacy = try JSONDecoder().decode(ClaudeSchedule.self, from: old)
  precondition(!legacy.allows("2.1.358"))
  _ = legacy.finish(ok, now: 1010)
  precondition(!legacy.allows("2.1.358"))
  print(
    "PASS · handshake binding, missing commands, update detection, one notification, blocked rollback, migration and recovery"
  )
}

import CryptoKit
do {
  let k = Curve25519.Signing.PrivateKey()
  let key = k.publicKey.rawRepresentation
  let bytes = Data("signed archive sample".utf8)
  let file = tmp.appendingPathComponent("archive")
  let sha = SHA256.hash(data: bytes).map {String(format:"%02x",$0)}.joined()
  let r = Release(version:"0.5.1",build:11,sha256:sha,size:bytes.count)
  let payload = try JSONEncoder().encode(r)
  let sig = try k.signature(for:payload)
  let signed = try JSONEncoder().encode(Release.Envelope(payload:payload,signature:sig))
  func accepts(_ envelope:Data,_ tag:String="v0.5.1",_ current:String="0.5.0",_ build:Int=10)->Bool {
    (try? Release.verify(envelope,key:key,tag:tag,current:current,build:build)) == r
  }
  precondition(accepts(signed))
  precondition(!accepts(signed,"v0.5.2") && !accepts(signed,"v0.5.1","0.6.0"))
  precondition(!accepts(signed,"v0.5.1","0.4.2",11))
  precondition(!accepts(signed,"v0.5.1","0.5.1"))
  let forged = try JSONEncoder().encode(Release.Envelope(payload:payload+Data([32]),signature:sig))
  precondition(!accepts(forged))
  for invalid in ["0.4.2/../x","-1.0.0","1.0.0-beta","0.00.2","0.5.0/"] {
    precondition((try? Release.parts(invalid)) == nil)
  }
  try bytes.write(to:file)
  try r.verifyArchive(file)
  try Data(repeating:0,count:bytes.count).write(to:file)
  precondition((try? r.verifyArchive(file)) == nil)
  precondition(!Release.due(21600,last:1,failed:false) && Release.due(21601,last:1,failed:false))
  precondition(Release.due(1801,last:1,failed:true))
  precondition(Release.delay(receiver:true,first:5,now:5)==900)
  precondition(Release.delay(receiver:false,first:5,now:5)==0)
  precondition(Release.delay(receiver:true,first:5,now:905)==0)
  print("PASS · signature, tampering, archive integrity, replay, version order, six-hour checks, retry and paired delay")
}

precondition(Release.nextCheck(last: 100, failed: false) == 21700)
precondition(Release.nextCheck(last: 100, failed: true) == 1900)
precondition(!Release.due(1899, last: 100, failed: true))
precondition(Release.due(1900, last: 100, failed: true))
precondition(Release.due(99, last: 100, failed: false))
print("PASS · next scheduled check, retry boundary and clock correction")

do {
  func summary(_ target: String? = nil, last: Double = 100, time: Double = 101,
               receiver: Bool = false, checks: Bool = true, auto: Bool = true,
               manual: Bool = false, retry: Bool = false, blocked: Bool = false,
               busy: Bool = false) -> MacUpdate {
    MacUpdate.summary(version: "0.5.2", now: time, last: last, attempt: 100, checks: checks,
      automatic: auto, retry: retry, target: target, blocked: blocked, busy: busy,
      manual: manual, receiver: receiver, seen: 100)
  }
  let r = "0.5.3"
  let scheduled = summary(r, receiver: true)
  precondition(scheduled.phase == .scheduled && scheduled.installAfter == 1000)
  precondition(summary(r, time: 1000, receiver: true).phase == .pending)
  precondition(summary(r, receiver: true, manual: true).phase == .pending)
  precondition(summary(r).phase == .pending && summary(r).installAfter == nil)
  precondition(summary(r, auto: false).phase == .available)
  precondition(summary(r, blocked: true).phase == .blocked)
  precondition(summary(r, busy: true).phase == .installing && summary(busy: true).phase == .checking)
  precondition(summary(last: 0).phase == .unchecked && summary(last: 0).checked == nil)
  precondition(summary().phase == .current && summary().nextCheck == 21700)
  precondition(summary(checks: false).nextCheck == nil && summary(retry: true).nextCheck == 1900)
  let device = Device(id:"test",name:"Test",ip:"100.64.0.1")
  var frame = Snapshot(device, Health(cpu:12,pressure:.normal,samples:[12]),[],at:100)
  let old = try JSONEncoder().encode(frame)
  precondition(Snapshot.decode(old,device)?.appUpdate == nil && Snapshot.decode(old,device) != nil)
  frame.appUpdate = scheduled
  let data = try JSONEncoder().encode(frame)
  let decoded = Snapshot.decode(data,device)
  precondition(decoded?.appUpdate == scheduled && decoded?.fresh(117) == false)
  let broken = Data(String(decoding:data,as:UTF8.self).replacingOccurrences(of:r,with:"private text").utf8)
  precondition(Snapshot.decode(broken,device) == nil)
  print("PASS · per-Mac versions, check and retry schedules, delayed and manual installs, legacy peers and invalid versions")
}

do {
  let scheduled = MacUpdate(version: "0.5.2", checked: 50, target: "0.5.3", phase: .scheduled,
    nextCheck: 21650, installAfter: 950)
  let live = scheduled.diagnostic(fresh: true)
  precondition(live.contains("scheduled v0.5.3") && live.contains("install after 1970-01-01T00:15:50Z"))
  let offline = scheduled.diagnostic(fresh: false)
  precondition(offline.contains("last known") && !offline.contains("0.5.3") && !offline.contains("install"))
  let queued = MacUpdate(version: "0.5.2", checked: 50, target: "0.5.3", phase: .pending,
    nextCheck: 21650, installAfter: nil).diagnostic(fresh: true)
  precondition(queued.contains("pending v0.5.3") && !queued.contains("next check"))
  print("PASS · fleet update diagnostics, scheduled deadline and offline suppression")
}

do {
  let mac = Device(id: "test", name: "Test", ip: "100.64.0.1")
  var snap = Snapshot(mac, Health(cpu: 31, pressure: .normal, samples: [31]), [], at: 100)
  func encoded() -> Data { try! JSONEncoder().encode(snap) }
  precondition(Snapshot.decode(encoded(), mac)?.resources == nil)
  let memory = MemoryReadout(total: 36864, used: 26800, compressed: 10000, cached: 8100, wired: 4200, swap: 4900)
  let leaders = ResourceSampler.top(["TestApp": 120, "B": 20, "C": 20, "D": 8, "E": 7, "F": 4, "/private/path": 900, "bad\n": 300])
  precondition(leaders.map(\.name) == ["TestApp","B","C","D","E"])
  let sample = Resources(sampled: 100, cpuTemp: 53, gpuTemp: 54, gpu: 21, memory: memory, uptime: 4000,
    gpuHistory: [21], ramHistory: [73], apps: AppLeaders(cpu: leaders, gpu: [], memory: []))
  precondition(sample.fresh(116) && !sample.fresh(117) && !sample.fresh(94))
  snap.resources = sample.shared(includeApps: false)
  precondition(!String(decoding: encoded(), as: UTF8.self).contains("TestApp"))
  precondition(Snapshot.decode(encoded(), mac)?.resources?.memory?.swap == 4900)
  snap.resources = sample.shared(includeApps: true)
  precondition(Snapshot.decode(encoded(), mac)?.resources?.apps?.cpu.first?.name == "TestApp")
  snap.resources?.apps = AppLeaders(cpu: [], gpu: [], memory: [AppLoad(name: "/private/path", value: 1)])
  precondition(Snapshot.decode(encoded(), mac) == nil)
  snap.resources = Resources(sampled: 100, cpuTemp: 200, gpuTemp: nil, gpu: nil, memory: nil, uptime: 1,
    gpuHistory: [], ramHistory: [])
  precondition(Snapshot.decode(encoded(), mac) == nil)
  print("PASS · resource sharing, legacy snapshots, freshness, ranking, privacy and validation")
}

do {
  func quota(_ label: String, _ left: Double, _ age: Double, _ reset: Double) -> Budget {
    Budget(provider: .claude, account: "a", window: label, left: left,
      reset: now + reset, sampled: now - age)
  }
  let weekly = quota("Weekly", 8, 60, 5000)
  let short = quota("5 hours", 8, 10, 2000)
  let stale = quota("Fable", 2, 910, 3000)
  precondition(Budget.headline([], now: now) == nil)
  precondition(Budget.headline([weekly, short, stale], now: now) == short)
  precondition(Budget.headline([short, quota("Weekly", 4, 10, 5000)], now: now)?.left == 4)
  precondition(Budget.headline([stale, quota("Old", 1, 2000, 9000)], now: now) == stale)
  let load = AppLoad(name: "Xcode", value: 320)
  precondition(load.fraction(memory: false, capacity: nil) == 0.32)
  precondition(load.fraction(memory: true, capacity: 1280) == 0.25)
  precondition(load.fraction(memory: true, capacity: 100) == 1)
  print("PASS · quota priority, stale readings, ties, app percentage and RAM scales")
}

do {
  let installed = URL(fileURLWithPath: "/Users/test/Applications/AgentLineage.app")
  let other = URL(fileURLWithPath: "/tmp/AgentLineage.app")
  precondition(UpdatePolicy.checks(explicit: nil, returning: false))
  precondition(!UpdatePolicy.checks(explicit: nil, returning: true))
  precondition(!UpdatePolicy.checks(explicit: false, returning: false))
  precondition(UpdatePolicy.checks(explicit: true, returning: true))
  precondition(UpdatePolicy.redirect(from: other, installed: installed, current: 16, target: 17, managed: false))
  precondition(UpdatePolicy.redirect(from: other, installed: installed, current: 17, target: 17, managed: true))
  precondition(!UpdatePolicy.redirect(from: other, installed: installed, current: 17, target: 16, managed: true))
  precondition(!UpdatePolicy.redirect(from: installed, installed: installed, current: 17, target: 17, managed: true))
  precondition(UpdatePolicy.announce(build: 18, notified: 17, enabled: true, blocked: false))
  precondition(!UpdatePolicy.announce(build: 18, notified: 18, enabled: true, blocked: false))
  precondition(!UpdatePolicy.announce(build: 18, notified: 17, enabled: false, blocked: false))
  precondition(!UpdatePolicy.announce(build: 18, notified: 17, enabled: true, blocked: true))
  print("PASS · launch selection, fresh installs, opt-outs, notification deduplication and blocked builds")
}

do {
  var retry = SSHBackoff()
  for delay in [5, 10, 20, 40, 80, 160, 300, 300] {
    precondition(retry.next(connected: false) == delay)
  }
  precondition(retry.next(connected: true) == 5)
  precondition(retry.next(connected: false) == 10)
  print("PASS · SSH retry growth, cap and reset")
}

do {
  let config = Data(#"{"oauthAccount":{"accountUuid":"example"}}"#.utf8)
  let other = Data(#"{"oauthAccount":{"accountUuid":"other"}}"#.utf8)
  let iso = ISO8601DateFormatter()
  let stamp = iso.string(from: Date(timeIntervalSince1970: now))
  let reset = iso.string(from: Date(timeIntervalSince1970: now + 3600))
  let fields = [stamp, "5 hours", "100", reset, "Weekly", "30", reset]
  let sample = DesktopQuota.capture(fields, config: config, now: now)!
  precondition(sample.limits.map(\.left) == [0, 70])
  precondition(sample.select([], config: other, now: now).isEmpty)
  precondition(DesktopQuota.capture(fields, config: config, now: now + 901) == nil)
  precondition(DesktopQuota.capture(fields + ["Weekly", "10", reset], config: config, now: now) == nil)
  let newer = Budget(provider: .claude, account: sample.account, window: "Weekly", left: 60,
    reset: now + 3600, sampled: now + 30)
  precondition(sample.select([newer], config: config, now: now + 30) == [newer])
  var check = ClaudeSchedule()
  _ = check.finish(ClaudeCheck(identity: "fixture", version: "2.1.358", outcome: .unavailable,
    diagnostic: .cachePending), now: now)
  precondition(!check.reconcileCache(sample.limits, now: now))
  print("PASS · Desktop quota import, account binding, expiry, newer cache and verification isolation")
}

do {
  let config = Data(#"{"oauthAccount":{"accountUuid":"sample"}}"#.utf8)
  let instant = Date(timeIntervalSince1970: epoch("2026-12-30T03:25:31Z")!)
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
  let rows = [
    ("5-hour limit", "100% used · Resets at 7:50 PM"),
    ("Weekly · All models", "30% used · Resets Mon 2:00 AM"),
    ("Weekly · Fable", "0% used · Resets Mon 2:00 AM"),
  ]
  let report = DesktopLimits.parse(rows, config: config, now: instant, calendar: calendar)!
  precondition(report.limits.map(\.left) == [0, 70, 100])
  precondition(report.limits[0].reset == epoch("2026-12-30T03:50:00Z"))
  precondition(report.limits[1].reset == epoch("2027-01-04T10:00:00Z"))
  precondition(DesktopLimits.parse(rows + [rows[0]], config: config, now: instant, calendar: calendar) == nil)
  precondition(DesktopLimits.parse(Array(rows.dropFirst()), config: config, now: instant, calendar: calendar) == nil)
  precondition(DesktopLimits.parse(rows, config: config, now: instant.addingTimeInterval(1800), calendar: calendar) == nil)
  print("PASS · Claude Desktop limits, time zones, weekly rollover and rejection of ambiguous readings")
}

do {
  let config = Data(#"{"oauthAccount":{"accountUuid":"sample"}}"#.utf8)
  let instant = Date(timeIntervalSince1970: epoch("2026-12-30T03:53:30Z")!)
  let rows = [
    ("reset", "Resets Wed 12:50 AM"), ("Current session", "7"),
    ("reset", "Resets Monday 2:00 AM"), ("This week", "30"), ("Fable", "0")
  ]
  let report = DesktopLimits.dashboard(rows, config: config, now: instant)
  precondition(report?.limits.map(\.left) == [93, 70, 100])
  print("PASS · Desktop dashboard session and weekly limits")
}

do {
  precondition(DesktopLimits.age("Last updated: just now") == 0)
  precondition(DesktopLimits.age("Last updated: less than a minute ago") == 0)
  precondition(DesktopLimits.usageEntry("Usage 57% · resets 12:50 AM"))
  precondition(!DesktopLimits.usageEntry("Usage 101% · resets 12:50 AM"))
  precondition(!DesktopLimits.usageEntry("Usage settings"))
  precondition(DesktopLimits.age("Last updated: 13 minutes ago") == 780)
  precondition(DesktopLimits.age("Last updated: 1 minute ago") == 60)
  precondition(DesktopLimits.age("Last updated: yesterday") == nil)
  precondition(DesktopLimits.age("Last updated: -1 minutes ago") == nil)
  print("PASS · Claude dashboard freshness and invalid timestamp handling")
}
