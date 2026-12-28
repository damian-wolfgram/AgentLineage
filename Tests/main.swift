import Foundation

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
