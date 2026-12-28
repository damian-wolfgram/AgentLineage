import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let feed = Feed()
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let pop = NSPopover()
  var timer: Timer?
  func applicationDidFinishLaunching(_ notification: Notification) {
    guard let button = item.button else { return }
    button.image =
      NSImage(
        systemSymbolName: "point.3.connected.trianglepath.dotted",
        accessibilityDescription: "AgentLineage")
      ?? NSImage(systemSymbolName: "flowchart", accessibilityDescription: "AgentLineage")
    button.target = self
    button.action = #selector(toggle)
    button.title = " …"
    pop.behavior = .transient
    let host = NSHostingController(rootView: Panel(feed: feed))
    host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
    pop.contentViewController = host
    feed.update = { [weak button] count in
      button?.title = count < 0 ? " !" : " \(count)"
      button?.toolTip =
        count < 0 ? "AgentLineage unavailable" : "AgentLineage · \(count) live jobs"
    }
    feed.refresh()
    timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
      self?.feed.refresh()
    }
    timer?.tolerance = 0.5
  }
  @objc func toggle() {
    if pop.isShown {
      pop.performClose(nil)
      return
    }
    guard let button = item.button else { return }
    feed.refresh()
    NSApp.activate()
    pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    pop.contentViewController?.view.window?.makeKey()
  }
}
if CommandLine.arguments.contains("--status") {
  let titles = names()
  let rows = try scan()
  print("Live", rows.filter(\.live).count, "History", rows.filter { !$0.live }.count)
  for r in rows.sorted(by: { $0.live && !$1.live }).prefix(25) {
    print(r.pid, r.engine.rawValue, r.status, r.label, groupName(r.group, titles), r.evidence)
  }
  exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
