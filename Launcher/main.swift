import Darwin
import Foundation

func fail(_ text: String, _ code: Int32 = 64) -> Never {
  FileHandle.standardError.write(Data(("agentlineage: " + text + "\n").utf8))
  exit(code)
}
let args = Array(CommandLine.arguments.dropFirst())
guard let split = args.firstIndex(of: "--"), split == 1 || split == 2, !args[0].isEmpty,
  args[0].count <= 120
else {
  fail("usage: agentlineage 'Short task' [report-path] -- -p [Claude flags]")
}
let flags = Array(args.dropFirst(split + 1))
guard flags.contains("-p") || flags.contains("--print") else {
  fail("expected Claude -p or --print")
}
let candidates =
  (env["PATH"] ?? "").split(separator: ":").filter { $0.hasPrefix("/") }.map {
    String($0) + "/claude"
  } + [home.path + "/.local/bin/claude"]
guard let binary = candidates.first(where: fm.isExecutableFile(atPath:)) else {
  fail("Claude CLI not found", 127)
}
let thread = valid(env["CODEX_THREAD_ID"])
if thread == nil {
  FileHandle.standardError.write(
    Data("agentlineage: no Codex thread ID, recording as unlinked\n".utf8))
}
let proc = Process()
proc.executableURL = URL(fileURLWithPath: binary)
proc.arguments = flags
proc.standardInput = FileHandle.standardInput
proc.standardOutput = FileHandle.standardOutput
proc.standardError = FileHandle.standardError
let model =
  flags.firstIndex(of: "--model").flatMap { $0 + 1 < flags.count ? flags[$0 + 1] : nil }
  ?? flags.first(where: { $0.hasPrefix("--model=") }).map { String($0.dropFirst(8)) }
let start = Date().timeIntervalSince1970
var run = Run(
  pid: 0, birth: 0, start: start, thread: thread, label: args[0], path: fm.currentDirectoryPath,
  model: model, report: split == 2 ? URL(fileURLWithPath: args[1]).standardizedFileURL.path : nil,
  tracked: true)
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
proc.waitUntilExit()
run.end = Date().timeIntervalSince1970
run.code = proc.terminationStatus + (proc.terminationReason == .uncaughtSignal ? 128 : 0)
save()
exit(run.code!)
