import Darwin
import Foundation

func fail(_ text: String, _ code: Int32 = 64) -> Never {
  FileHandle.standardError.write(Data(("agentlineage: " + text + "\n").utf8))
  exit(code)
}
var args = Array(CommandLine.arguments.dropFirst())
if args == ["hook", "claude"] {
  if let event = try? JSONDecoder().decode(
    ClaudeEvent.self, from: FileHandle.standardInput.readDataToEndOfFile())
  {
    try? hook(event)
  }
  exit(0)
}
var engine = Provider.claude
if args.first == "--provider" {
  guard args.count > 1, let choice = Provider.named(args[1]) else {
    fail("expected claude, codex or agy")
  }
  engine = choice
  args.removeFirst(2)
}
guard let split = args.firstIndex(of: "--"), split == 1 || split == 2, !args[0].isEmpty,
  args[0].count <= 120
else {
  fail(
    "usage: agentlineage [--provider claude|codex|agy] 'Short task' [report-path] -- [headless command flags]"
  )
}
let flags = Array(args.dropFirst(split + 1))
guard engine.headless(flags) else {
  fail("expected -p, --print, or codex exec")
}
let candidates =
  (env["PATH"] ?? "").split(separator: ":").filter { $0.hasPrefix("/") }.map {
    String($0) + "/" + engine.binary
  } + [home.path + "/.local/bin/" + engine.binary]
guard let binary = candidates.first(where: fm.isExecutableFile(atPath:)) else {
  fail("Provider CLI not found", 127)
}
let thread = valid(env["CODEX_THREAD_ID"])
let proc = Process()
proc.executableURL = URL(fileURLWithPath: binary)
proc.arguments = flags
proc.standardInput = FileHandle.standardInput
let streaming =
  engine == .agy
  && (flags.contains("--output-format=stream-json")
    || zip(flags, flags.dropFirst()).contains { $0.0 == "--output-format" && $0.1 == "stream-json" })
let pipe: Pipe? = streaming ? Pipe() : nil
if let pipe { proc.standardOutput = pipe } else { proc.standardOutput = FileHandle.standardOutput }
proc.standardError = FileHandle.standardError
let model =
  flags.firstIndex(of: "--model").flatMap { $0 + 1 < flags.count ? flags[$0 + 1] : nil }
  ?? flags.first(where: { $0.hasPrefix("--model=") }).map { String($0.dropFirst(8)) }
let start = Date().timeIntervalSince1970
var run = Run(
  pid: 0, birth: 0, start: start, thread: thread, label: args[0], path: fm.currentDirectoryPath,
  model: model, report: split == 2 ? URL(fileURLWithPath: args[1]).standardizedFileURL.path : nil,
  tracked: true)
run.provider = engine
run.project = projectPath(run.path)
if let sid = valid(env["CLAUDE_CODE_SESSION_ID"]) { run.origin = "Claude:" + sid }
if let sid = valid(env["AGENTLINEAGE_ANTIGRAVITY_ID"]) { run.origin = "Antigravity:" + sid }
if let origin = run.origin {
  run.thread = nil
  run.attribution = "Launcher · Supplied " + origin.components(separatedBy: ":")[0] + " ID"
}
let previous = (try? records()) ?? []
let ancestors = ProcessRef(pid: getpid()).ancestors()
resolveParent(&run, previous, ancestors)
if run.origin == nil && run.thread == nil && isatty(STDERR_FILENO) != 0 {
  run.origin = "Terminal"
  run.attribution = "Launcher · Terminal"
}
let signals = [SIGTERM, SIGINT, SIGHUP].map { sig -> DispatchSourceSignal in
  let source = DispatchSource.makeSignalSource(signal: sig, queue: .global())
  source.setEventHandler { if proc.isRunning { kill(proc.processIdentifier, sig) } }
  return source
}
do {
  try fm.createDirectory(
    at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  guard fm.isWritableFile(atPath: directory.path) else { fail("cannot write local registry", 73) }
  try proc.run()
} catch { fail(error.localizedDescription, 73) }
for s in signals {
  signal(Int32(s.handle), SIG_IGN)
  s.resume()
}
run.pid = proc.processIdentifier
run.birth = processStart(run.pid) ?? start
func save() {
  do { try run.save() } catch {
    FileHandle.standardError.write(Data("agentlineage: could not save tracking metadata\n".utf8))
  }
}
save()
if let pipe {
  // Forward each chunk immediately. Decode only IDs from bounded structured records.
  var parser = EventLines()
  while true {
    let bytes = pipe.fileHandleForReading.availableData
    if bytes.isEmpty { break }
    FileHandle.standardOutput.write(bytes)
    if parser.consume(bytes, run: &run) { save() }
  }
}
proc.waitUntilExit()
run.end = Date().timeIntervalSince1970
run.code = proc.terminationStatus + (proc.terminationReason == .uncaughtSignal ? 128 : 0)
save()
exit(run.code!)
