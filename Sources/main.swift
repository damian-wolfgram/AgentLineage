import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let feed = Feed()
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let pop = NSPopover()
  var timer: Timer?
  var sampler = HealthSampler()
  func tick() {
    Updates.shared.tick(feed)
    if Updates.shared.switching { return }
    #if !UPDATE_LAB
      feed.health = sampler.sample()
      feed.refreshResources()
      feed.refreshUsage()
      feed.update?(feed.warning.isEmpty ? feed.live.count : -1)
      feed.refresh()
    #endif
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    guard let button = item.button else { return }
    button.image =
      NSImage(
        systemSymbolName: "point.3.connected.trianglepath.dotted",
        accessibilityDescription: "AgentLineage")
      ?? NSImage(systemSymbolName: "flowchart", accessibilityDescription: "AgentLineage")
    let normalIcon = button.image
    let updateIcon = NSImage(size: NSSize(width: 23, height: 19), flipped: false) { rect in
      NSColor.systemBlue.setFill()
      NSBezierPath(ovalIn: NSRect(x: 2, y: 0.5, width: 18, height: 18)).fill()
      let arrow = NSBezierPath()
      arrow.move(to: NSPoint(x: 11, y: 4.5))
      arrow.line(to: NSPoint(x: 11, y: 14))
      arrow.move(to: NSPoint(x: 7, y: 10))
      arrow.line(to: NSPoint(x: 11, y: 14))
      arrow.line(to: NSPoint(x: 15, y: 10))
      arrow.lineWidth = 2
      NSColor.white.setStroke()
      arrow.stroke()
      return true
    }
    button.target = self
    button.action = #selector(toggle)
    button.title = " …"
    pop.behavior = .transient
    let host = NSHostingController(rootView: Panel(feed: feed))
    host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
    pop.contentViewController = host
    button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    feed.update = { [weak button, weak feed] count in
      guard let feed else { return }
      let h = feed.summary
      let countLabel = count < 0 ? "!" : String(count)
      let memory: String
      switch h.pressure {
      case .normal: memory = "✓"
      case .warning: memory = "⚠︎"
      case .critical: memory = "‼"
      case .unknown: memory = "?"
      }
      let visible =
        " " + countLabel + (feed.showHealth ? "  CPU " + h.percent + "  MEM " + memory : "")
      if button?.title != visible { button?.title = visible }
      let version = Updates.shared.offer?.version
      let icon = version == nil ? normalIcon : updateIcon
      if button?.image !== icon { button?.image = icon }
      let hint = version.map { " · Update available: v" + $0 } ?? ""
      let details =
        (count < 0 ? "AgentLineage unavailable" : "AgentLineage · " + backgroundCount(count))
        + " · " + h.summary
      button?.toolTip =
        (feed.pair == nil ? details : feed.machines.map { $0.detail }.joined(separator: "\n"))
        + hint + "\n" + backgroundHelp
      button?.setAccessibilityLabel(details + hint + ". " + backgroundHelp)
    }
    if DesktopAccess.enabled && UserDefaults.standard.bool(forKey: "requestDesktopPermission") {
      UserDefaults.standard.removeObject(forKey: "requestDesktopPermission")
      DesktopAccess.requestPermission()
    }
    Updates.trial { [self] in startMonitoring() }
  }
  func startMonitoring() {
    UpdateKit.retireBackups()
    #if UPDATE_LAB
      let root = UpdateKit.root
      try? Data(UpdateKit.version.utf8).write(
        to: root.appendingPathComponent("running"), options: .atomic)
      if CommandLine.arguments.contains("--update-trial") { exit(0) }
      Updates.shared.checks = true
      Updates.shared.automatic = true
      UserDefaults.standard.removeObject(forKey: "failedBuild")
      UserDefaults.standard.removeObject(forKey: "releaseAttempt")
      DispatchQueue.main.asyncAfter(deadline: .now() + 40) { NSApp.terminate(nil) }
    #else
      feed.pair?.start()
    #endif
    tick()
    timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
      self?.tick()
    }
    timer?.tolerance = 0.5
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Updates.shared.switching ? .terminateCancel : .terminateNow
  }
  @objc func toggle() {
    if pop.isShown {
      pop.performClose(nil)
      return
    }
    guard let button = item.button else { return }
    feed.refresh()
    if feed.usageVisible { feed.requestClaude() }
    NSApp.activate()
    pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    pop.contentViewController?.view.window?.makeKey()
  }
}
signal(SIGPIPE, SIG_IGN)
if CommandLine.arguments.dropFirst().first == "--exchange" {
  guard CommandLine.arguments.count == 3, let pair = Pairing.load() else { exit(2) }
  do {
    try pair.respond(CommandLine.arguments[2])
    exit(0)
  } catch { exit(1) }
}
if CommandLine.arguments.contains("--update-status") {
  let d = UserDefaults.standard
  print(
    "Version", UpdateKit.version, "build", UpdateKit.build, "checks",
    d.bool(forKey: "checkReleases"), "automatic", d.bool(forKey: "installReleases"))
  let stamp = ISO8601DateFormatter()
  func timestamp(_ time: Double) -> String {
    stamp.string(from: Date(timeIntervalSince1970: time))
  }
  let last = d.double(forKey: "lastReleaseCheck")
  print("Last checked", last > 0 ? timestamp(last) : "Never")
  print("Status", d.string(forKey: "releaseStatus") ?? "No checks yet")
  let attempt = d.double(forKey: "releaseAttempt")
  let retry = d.bool(forKey: "releaseRetry")
  let now = Date().timeIntervalSince1970
  if !d.bool(forKey: "checkReleases") {
    print("Automatic checks off")
  } else if Release.due(now, last: attempt, failed: retry) {
    print("Automatic check due")
  } else {
    print(
      retry ? "Next retry" : "Next scheduled check",
      timestamp(Release.nextCheck(last: attempt, failed: retry)))
  }
  exit(0)
}
if CommandLine.arguments.contains("--fleet-updates") {
  guard let pair = Pairing.load(), pair.enabled else {
    print("No active pairing. Use --update-status for this Mac.")
    exit(1)
  }
  let now = Date().timeIntervalSince1970
  for device in [pair.local] + pair.peers {
    guard let snapshot = Snapshot.read(device), let update = snapshot.appUpdate else {
      print(device.id, "Update details unavailable")
      continue
    }
    print(device.id, update.diagnostic(fresh: snapshot.fresh(now)))
  }
  exit(0)
}
if CommandLine.arguments.contains("--fleet") {
  guard let pair = Pairing.load() else {
    print("Not paired")
    exit(1)
  }
  let now = Date().timeIntervalSince1970
  let titles = names()
  print(pair.enabled ? "Sharing" : "Paused")
  for d in [pair.local] + pair.peers {
    guard let s = Snapshot.read(d) else {
      print(d.id, "Pending")
      continue
    }
    let live = s.rows(d, at: now).filter { $0.live }
    print(
      d.id, s.fresh(now) ? "Online" : "Offline", "age", Int(now - s.time), "live", live.count,
      "history", s.jobs.filter { $0.end != nil }.count, s.health.summary, "·",
      d.displaying(s.computerName).name)
    for r in live {
      print(
        r.pid, r.engine.rawValue, String(r.group.prefix(8)),
        titles[r.group] != nil ? "indexed" : "unresolved")
    }
  }
  exit(0)
}
if CommandLine.arguments.contains("--desktop-refresh-status") {
  let defaults = UserDefaults.standard
  print("Enabled", DesktopAccess.enabled, "Attempt", defaults.double(forKey: "desktopQuotaAttempt"),
    "Status", defaults.string(forKey: "desktopQuotaStatus") ?? "Waiting")
  exit(0)
}
if CommandLine.arguments.contains("--claude-refresh-status") {
  let c = ClaudeSchedule.saved
  print(
    "Claude Code", c.version ?? "unknown", "compatibility",
    c.history?.mapValues { $0.rawValue } ?? [:])
  print("Diagnostic", c.diagnostic?.rawValue ?? "none", "cache only", c.blocked)
  print(
    "enabled", UserDefaults.standard.bool(forKey: "autoClaude"), "outcome",
    c.outcome?.rawValue ?? "none", "verified", c.verified, "attempt", c.lastAttempt,
    "last verified", c.lastVerified, "retry", c.retryAfter)
  exit(0)
}
if CommandLine.arguments.dropFirst().first == "--import-claude-desktop" {
  let now = Date().timeIntervalSince1970
  let config = try Data(contentsOf: home.appendingPathComponent(".claude.json"))
  guard let reading = DesktopQuota.capture(Array(CommandLine.arguments.dropFirst(2)), config: config, now: now)
  else { print("Invalid or expired reading. Supply observation time, then window, percent used and reset time."); exit(2) }
  let file = DesktopQuota.file
  if let data = try? Data(contentsOf: file), let old = try? JSONDecoder().decode(DesktopQuota.self, from: data),
    old.account == reading.account && old.sampled >= reading.sampled { exit(2) }
  try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
    attributes: [.posixPermissions: 0o700])
  try JSONEncoder().encode(reading).write(to: file, options: .atomic)
  print("Imported", reading.limits.count, "Claude Desktop windows")
  exit(0)
}
if CommandLine.arguments.contains("--usage") {
  guard let pair = Pairing.load() else { exit(1) }
  let now = Date()
  let reports = ([pair.local] + (pair.enabled ? pair.peers : [])).compactMap { d -> UsageReport? in
    guard let s = Snapshot.read(d), s.fresh(now.timeIntervalSince1970) else { return nil }
    return s.usage
  }
  let merged = UsageReport.merge(
    reports, day: Calendar.current.startOfDay(for: now).timeIntervalSince1970,
    now: now.timeIntervalSince1970)
  print(String(decoding: try JSONEncoder().encode(merged), as: UTF8.self))
  exit(0)
}
if CommandLine.arguments.contains("--resources") {
  let sampler = ResourceSampler()
  _ = sampler.sample()
  Thread.sleep(forTimeInterval: 1)
  print(String(decoding: try JSONEncoder().encode(sampler.sample()), as: UTF8.self))
  exit(0)
}
if CommandLine.arguments.contains("--health") {
  var sampler = HealthSampler()
  _ = sampler.sample()
  Thread.sleep(forTimeInterval: 1)
  print(sampler.sample().summary)
  exit(0)
}
if CommandLine.arguments.contains("--status") {
  let titles = names()
  let rows = try scan().filter(ClaudeRefresh.visible)
  print("Live", rows.filter(\.live).count, "History", rows.filter { !$0.live }.count)
  for r in rows.sorted(by: { $0.live && !$1.live }).prefix(25) {
    print(r.pid, r.engine.rawValue, r.status, r.label, groupName(r.group, titles), r.evidence)
  }
  exit(0)
}
#if !UPDATE_LAB
  // CLI, exchange and trial handoffs must never be redirected.
  if !CommandLine.arguments.contains("--update-trial"),
    let destination = UpdateKit.preferredInstall()
  {
    let running = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    if running.contains(where: { $0.bundleURL?.standardizedFileURL.path == destination.path }) {
      exit(0)
    }
    if (try? UpdateKit.run("/usr/bin/open", ["-n", "-g", destination.path])) != nil { exit(0) }
  }
#endif
UpdatePolicy.initialize(UserDefaults.standard)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
