import AppKit
import ApplicationServices

enum DesktopAccess {
  static var enabled: Bool { UserDefaults.standard.bool(forKey: "desktopQuotaRefresh") }

  private static let target = "com.anthropic.claudefordesktop"
  static func trusted(prompt: Bool = false) -> Bool {
    var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt]
    if #available(macOS 27.3, *) {
      options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = target
    }
    return AXIsProcessTrustedWithOptions(options as CFDictionary)
  }
  static func requestPermission() { _ = trusted(prompt: true) }

  private static func value(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
    return value
  }

  private static func text(_ node: AXUIElement, _ key: String) -> String {
    value(node, key) as? String ?? ""
  }

  private static func elements(_ root: AXUIElement, roles: Set<String>) -> [AXUIElement] {
    var queue = [root], found = [AXUIElement]()
    let deadline = ProcessInfo.processInfo.systemUptime + 2
    var index = 0
    while index < queue.count && index < 1600 && ProcessInfo.processInfo.systemUptime < deadline {
      let item = queue[index]
      index += 1
      let kind = text(item, kAXRoleAttribute)
      if roles.contains(kind) { found.append(item) }
      if ["AXTextArea", "AXTextField", "AXStaticText", "AXLink", "AXHeading", "AXImage"].contains(kind) {
        continue
      }
      if let children = value(item, kAXChildrenAttribute) as? [AXUIElement] {
        queue.insert(contentsOf: children.prefix(1600 - queue.count), at: index)
      }
    }
    return found
  }

  private static func label(_ item: AXUIElement) -> String {
    for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, "AXLabel"] {
      let title = text(item, attribute)
      if !title.isEmpty { return title }
    }
    return ""
  }

  private struct Dashboard {
    let reading: DesktopQuota?
    let age: Int?
    let refresh: AXUIElement?
  }
  private static func dashboard(_ window: AXUIElement, config: Data) -> Dashboard? {
    let nodes = elements(window, roles: ["AXLevelIndicator", "AXProgressIndicator", "AXStaticText", "AXButton"])
    var age: Int?
    var buttons: [AXUIElement] = []
    var items: [(String, String)] = []
    for node in nodes {
      let role = text(node, kAXRoleAttribute)
      if role == "AXButton" {
        if label(node) == "Refresh" { buttons.append(node) }
      } else if role == "AXStaticText" {
        let line = text(node, kAXValueAttribute)
        if let seconds = DesktopLimits.age(line) { age = seconds }
        if line.hasPrefix("Resets ") { items.append(("reset", line)) }
        if line.hasPrefix("Fable "), let start = line.range(of: "Resets ") {
          items.append(("reset", String(line[start.lowerBound...])))
        }
      } else {
        let name = label(node)
        if ["Current session", "This week", "Fable"].contains(name),
          let number = value(node, kAXValueAttribute) as? NSNumber
        {
          items.append((name, number.stringValue))
        }
      }
    }
    guard items.contains(where: { $0.0 == "Current session" }),
      items.contains(where: { $0.0 == "This week" }) else { return nil }
    let reading = age.flatMap {
      DesktopLimits.dashboard(items, config: config, now: Date().addingTimeInterval(-Double($0)))
    }
    return Dashboard(reading: reading, age: age, refresh: buttons.count == 1 ? buttons.first : nil)
  }

  private static func limits(_ window: AXUIElement, config: Data) -> DesktopQuota? {
    let rows = elements(window, roles: ["AXLevelIndicator", "AXProgressIndicator"]).compactMap { item -> (String, String)? in
      let title = label(item)
      guard title == "5-hour limit" || title.hasPrefix("Weekly · ") else { return nil }
      for key in ["AXValueDescription", "AXDescription", "AXHelp", "AXDetails"] {
        let details = text(item, key)
        if details.contains("% used · Resets ") { return (title, details) }
      }
      return nil
    }
    return DesktopLimits.parse(rows, config: config, now: Date())
  }

  static func refresh() -> String {
    guard trusted() else { return "Allow Accessibility in System Settings." }
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: target)
    guard let app = apps.first, apps.count == 1, !app.isHidden else {
      return "Waiting for Claude Desktop to be open in the background."
    }
    let source = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(source, 0.4)
    let windows = value(source, kAXWindowsAttribute) as? [AXUIElement] ?? []
    let visible = windows.filter { value($0, kAXMinimizedAttribute) as? Bool != true }
    let preferred = value(source, kAXMainWindowAttribute) ?? value(source, kAXFocusedWindowAttribute)
    var candidates = visible
    if let preferred, CFGetTypeID(preferred) == AXUIElementGetTypeID() {
      let window = preferred as! AXUIElement
      if value(window, kAXMinimizedAttribute) as? Bool != true {
        candidates = [window] + visible.filter { !CFEqual($0, window) }
      }
    }
    // A minimized window can still expose its web controls. Never raise it.
    if candidates.isEmpty && windows.count == 1 { candidates = windows }
    guard !candidates.isEmpty else { return "No visible Claude window · AX windows: \(windows.count)" }
    let configPath = home.appendingPathComponent(".claude.json")
    guard let config = try? Data(contentsOf: configPath), let account = DesktopQuota.account(config)
    else { return "Claude Code account unavailable." }
    func save(_ sample: DesktopQuota) -> String {
      var reading = sample
      for i in reading.limits.indices { reading.limits[i].automaticDesktop = true }
      guard let updated = try? Data(contentsOf: configPath), DesktopQuota.account(updated) == account
      else { return "Claude Code account changed." }
      do {
        try JSONEncoder().encode(reading).write(to: DesktopQuota.file, options: .atomic)
        return "Claude Desktop · Updated " + Date().formatted(date: .omitted, time: .shortened)
      } catch { return "Unable to save Claude Desktop quota." }
    }
    func readDashboard(_ window: AXUIElement, _ report: Dashboard) -> String {
      if let age = report.age, age < 60, let reading = report.reading { return save(reading) }
      guard let refresh = report.refresh, enabled,
        AXUIElementPerformAction(refresh, kAXPressAction as CFString) == .success
      else { return "Waiting for Claude’s usage dashboard to refresh." }
      for _ in 0..<6 {
        Thread.sleep(forTimeInterval: 0.5)
        guard enabled else { return "Claude Desktop refresh disabled." }
        if let next = dashboard(window, config: config), let age = next.age, age < 60,
          let reading = next.reading { return save(reading) }
      }
      return "Waiting for a fresh Claude Desktop reading."
    }

    func accountUsage(_ window: AXUIElement) -> String {
      func idle() -> Bool { enabled && !app.isActive && !app.isHidden }
      func entries() -> [AXUIElement] {
        elements(window, roles: ["AXMenuItem", "AXButton", "AXGroup"]).filter {
          DesktopLimits.usageEntry(label($0))
        }
      }
      let accounts = elements(window, roles: ["AXPopUpButton"]).filter {
        label($0).hasSuffix(" Max") || label($0).hasSuffix(" Pro")
      }
      guard accounts.count == 1, let account = accounts.first, entries().isEmpty,
        idle(), AXUIElementPerformAction(account, kAXPressAction as CFString) == .success
      else { return "Waiting for Claude’s account menu." }
      Thread.sleep(forTimeInterval: 0.35)
      let choices = entries()
      guard idle() else { return "Waiting for Claude Desktop to be idle." }
      guard choices.count == 1, let choice = choices.first,
        AXUIElementPerformAction(choice, kAXPressAction as CFString) == .success
      else {
        if idle() { _ = AXUIElementPerformAction(account, kAXPressAction as CFString) }
        return "Claude’s Usage menu unavailable · matches: \(choices.count)"
      }
      for _ in 0..<5 {
        Thread.sleep(forTimeInterval: 0.35)
        guard idle() else { return "Waiting for Claude Desktop to be idle." }
        guard let report = dashboard(window, config: config) else { continue }
        let result = readDashboard(window, report)
        if idle() {
          let close = elements(window, roles: ["AXButton"]).filter { label($0) == "Close" }
          if close.count == 1, let button = close.first, idle() {
            _ = AXUIElementPerformAction(button, kAXPressAction as CFString)
          }
        }
        return result
      }
      return "Waiting for Claude’s Usage dashboard."
    }

    var match: (AXUIElement, AXUIElement)?
    for candidate in candidates.prefix(4) {
      let buttons = elements(candidate, roles: ["AXPopUpButton", "AXButton"]).filter {
        label($0).hasPrefix("View usage limits")
      }
      if let report = dashboard(candidate, config: config) {
        return readDashboard(candidate, report)
      }
      if app.isActive { return "Waiting for Claude’s Usage dashboard or a background window." }
      if buttons.count > 1 { return "Multiple Claude usage controls." }
      if let button = buttons.first {
        match = (candidate, button)
        break
      }
    }
    guard let (window, button) = match else {
      guard candidates.count == 1, let window = candidates.first else {
        return "Waiting for a single Claude window."
      }
      return accountUsage(window)
    }
    guard elements(window, roles: ["AXLevelIndicator", "AXProgressIndicator"]).allSatisfy({
      label($0) != "5-hour limit"
    }) else { return "Waiting for the usage panel to close." }
    guard !app.isActive, enabled, AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    else { return "Claude Desktop did not open the usage panel." }
    defer {
      if !app.isActive && enabled {
        let controls = elements(window, roles: ["AXPopUpButton", "AXButton"]).filter {
          label($0).hasPrefix("View usage limits")
        }
        if controls.count == 1, let current = controls.first, !app.isActive {
          _ = AXUIElementPerformAction(current, kAXPressAction as CFString)
        }
      }
    }
    for _ in 0..<4 {
      Thread.sleep(forTimeInterval: 0.35)
      guard !app.isActive, enabled else { return "Waiting for Claude Desktop to be idle." }
      guard let reading = limits(window, config: config) else { continue }
      return save(reading)
    }
    return "Waiting for complete Claude Desktop limits."
  }
}
