import Foundation

// Desktop exposes the usage panel's reset times in the current local time zone.
enum DesktopLimits {
  static func reset(_ text: String, now: Date, calendar: Calendar) -> Date? {
    let words = text.split(separator: " ")
    guard words.count == 4, words[0] == "Resets", ["AM", "PM"].contains(words[3]) else { return nil }
    let clock = words[2].split(separator: ":")
    guard clock.count == 2, let h = Int(clock[0]), let m = Int(clock[1]),
      (1...12).contains(h), (0...59).contains(m) else { return nil }
    let hour = h % 12 + (words[3] == "PM" ? 12 : 0)
    var components = DateComponents(hour: hour, minute: m, second: 0)
    if words[1] != "at" {
      guard let index = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].firstIndex(of: String(words[1].prefix(3)))
      else { return nil }
      components.weekday = index + 1
    }
    return calendar.nextDate(after: now, matching: components, matchingPolicy: .strict)
  }

  static func dashboard(_ items: [(String, String)], config: Data, now: Date) -> DesktopQuota? {
    var resets: [String] = []
    var rows: [(String, String)] = []
    for (name, value) in items {
      if name == "reset" { resets.append(value) }
      if name == "Current session", let reset = resets.last {
        rows.append(("5-hour limit", value + "% used · " + reset))
      }
      if name == "This week", let reset = resets.last {
        rows.append(("Weekly · All models", value + "% used · " + reset))
      }
      if name == "Fable", let reset = resets.last {
        rows.append(("Weekly · Fable", value + "% used · " + reset))
      }
    }
    return parse(rows, config: config, now: now)
  }

  static func parse(_ rows: [(String, String)], config: Data, now: Date, calendar: Calendar = .current)
    -> DesktopQuota?
  {
    let iso = ISO8601DateFormatter()
    var fields = [iso.string(from: now)]
    for (label, details) in rows {
      let name: String
      switch label {
      case "5-hour limit": name = "5 hours"
      case "Weekly · All models": name = "Weekly"
      case let title where title.hasPrefix("Weekly · "): name = title
      default: continue
      }
      let parts = details.components(separatedBy: "% used · ")
      guard parts.count == 2, let reset = reset(parts[1], now: now, calendar: calendar),
        reset.timeIntervalSince(now) <= (name == "5 hours" ? 18000 : 604800)
      else { return nil }
      fields += [name, parts[0], iso.string(from: reset)]
    }
    guard fields.contains("Weekly"), fields.contains("5 hours") else { return nil }
    return DesktopQuota.capture(fields, config: config, now: now.timeIntervalSince1970)
  }
}
