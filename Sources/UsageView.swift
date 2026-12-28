import SwiftUI
import UserNotifications

enum Page: String, CaseIterable {
  case agents = "Agents"
  case macs = "Macs"
  case usage = "Usage"
  case settings = "Settings"
  var icon: String {
    switch self {
    case .agents: return "point.3.connected.trianglepath.dotted"
    case .macs: return "desktopcomputer"
    case .usage: return "chart.bar.fill"
    case .settings: return "gearshape"
    }
  }
}
struct Pages: View {
  @Binding var page: Page
  var body: some View {
    HStack(spacing: 3) {
      ForEach(Page.allCases, id: \.self) { p in
        Button {
          page = p
        } label: {
          Label(p.rawValue, systemImage: p.icon).font(.callout.weight(.medium))
            .foregroundStyle(page == p ? accent : Color.secondary)
            .frame(maxWidth: .infinity).frame(height: 32)
            .background(
              page == p ? accent.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).accessibilityAddTraits(page == p ? .isSelected : [])
      }
    }.padding(4).overlay(RoundedRectangle(cornerRadius: 12).stroke(.secondary.opacity(0.2)))
      .padding(.horizontal, 14).padding(.bottom, 10)
  }
}
extension Feed {
  func report(_ machine: String = "") -> UsageReport {
    var reports = [UsageReport]()
    if let localUsage, machine.isEmpty || machine == pair?.local.id { reports.append(localUsage) }
    for m in remote where m.health != nil && (machine.isEmpty || machine == m.id) {
      if let u = m.usage { reports.append(u) }
    }
    return .merge(
      reports, day: Calendar.current.startOfDay(for: now).timeIntervalSince1970,
      now: now.timeIntervalSince1970)
  }
  func refreshUsage(force: Bool = false) {
    let clock = Date().timeIntervalSince1970
    guard !reading else { return }
    let schedule = checks
    let inspect =
      autoClaude && ownsClaude
      && (clock - lastInspection >= 30 || pendingOpen || force
        || schedule.due(now: clock, opened: false))
    let binary = inspect ? ClaudeBinary.installed() : nil
    if inspect { lastInspection = clock }
    let check =
      inspect && schedule.needsCheck(binary?.identity ?? "absent", now: clock, opened: pendingOpen)
    verifying = check
    pendingOpen = false
    guard check || force || clock - lastRead > 60 || clock < lastRead else { return }
    lastRead = clock
    reading = true
    let id = pair?.local.id ?? "local"
    DispatchQueue.global(qos: .utility).async { [self] in
      let outcome = check ? ClaudeRefresh.check(binary, schedule: schedule) : nil
      let report = self.reader.read(id, force: force)
      DispatchQueue.main.async { [self] in
        if let outcome {
          self.verifying = false
          let notify = self.checks.finish(outcome, now: clock)
          self.checks.save()
          if notify && self.autoClaude {
            let content = UNMutableNotificationContent()
            content.title = "Claude quota refresh paused"
            content.body = self.claudeStatus
            UNUserNotificationCenter.current().add(
              UNNotificationRequest(
                identifier: "claude-compatibility", content: content, trigger: nil)
            ) { [weak self] error in
              if error != nil {
                DispatchQueue.main.async {
                  self?.notice = "Allow notifications in System Settings."
                }
              }
            }
          }
        }
        self.localUsage = report
        self.reading = false
        self.lastWrite = 0
        self.refresh()
      }
    }
  }
  func warnUsage() {
    guard !levels.isEmpty else { return }
    for q in report().budgets {
      guard let n = thresholds.check(q, levels: levels, now: now.timeIntervalSince1970) else {
        continue
      }
      UserDefaults.standard.set(try? JSONEncoder().encode(thresholds), forKey: "quota-sent")
      let content = UNMutableNotificationContent()
      content.title = q.provider.rawValue + " · " + q.window
      content.body =
        "\(Int(q.left))% remaining · threshold \(n)% · resets in "
        + q.countdown(now.timeIntervalSince1970)
      UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
      ) { [weak self] error in
        if error != nil {
          DispatchQueue.main.async {
            self?.notice = "Check notification permissions in System Settings."
          }
        }
      }
    }
  }
}
struct UsagePanel: View {
  @ObservedObject var feed: Feed
  @Binding var machine: String
  var time: Double { feed.now.timeIntervalSince1970 }
  var body: some View {
    let report = feed.report(machine)
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("Remaining quota").font(.headline)
          Spacer()
          if feed.reading { ProgressView().controlSize(.small) }
          if feed.pair != nil { DevicePicker(feed: feed, machine: $machine) }
        }
        ForEach(Provider.allCases, id: \.rawValue) { p in
          UsageCard(provider: p, report: report, time: time, status: feed.claudeStatus)
        }
        Text(
          "Today starts at local midnight. Counts cover visible session logs, including cached tokens. Quotas reflect provider limits across devices."
        ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.padding(.horizontal, 16).padding(.vertical, 8)
    }.onAppear { feed.requestClaude() }
  }
}
struct UsageCard: View {
  let provider: Provider, report: UsageReport, time: Double, status: String
  var tint: Color { provider == .claude ? .brown : provider == .codex ? accent : .purple }
  var body: some View {
    let limits = report.budgets.filter { $0.provider == provider }
    let counts = report.counts.filter { $0.provider == provider }
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Circle().fill(tint).frame(width: 9, height: 9)
        Text(provider.rawValue).font(.headline)
        Spacer()
        if let t = limits.map({ $0.sampled }).min() {
          Text("Checked " + (time - t < 60 ? "just now" : "\(Int(max(0,time-t)/60))m ago")).font(
            .caption
          ).foregroundStyle(.secondary)
        }
      }
      if limits.isEmpty { Text("Quota unavailable").font(.callout).foregroundStyle(.secondary) }
      ForEach(limits) { q in
        let fresh = q.fresh(time)
        let color: Color =
          !fresh ? .secondary : q.left <= 10 ? .red : q.left <= 25 ? .orange : green
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            Text(q.window).lineLimit(1)
            if Set(limits.map { $0.account }).count > 1 {
              Text("· " + String(q.account.prefix(4))).foregroundStyle(.secondary)
            }
            Spacer()
            Text(
              (fresh ? "" : "Last seen ")
                + q.left.formatted(.number.precision(.fractionLength(0...1))) + "%"
            ).fontWeight(.semibold).foregroundStyle(color)
            Text("· " + q.countdown(time) + " to reset").foregroundStyle(.secondary)
          }.font(.callout).monospacedDigit()
          GeometryReader { g in
            ZStack(alignment: .leading) {
              Capsule().fill(Color.secondary.opacity(0.16))
              Capsule().fill(color).frame(width: g.size.width * q.left / 100)
            }
          }.frame(height: 6).help("Resets " + Date(timeIntervalSince1970: q.reset).formatted())
        }
      }
      if provider == .claude {
        Text(status).font(.caption).foregroundStyle(.secondary)
      }
      Divider()
      HStack {
        Text("TODAY").fontWeight(.medium)
        Spacer()
        Text(
          provider == .agy
            ? "Conversations" : provider == .codex ? "Reports  ·  Tokens" : "Responses  ·  Tokens")
      }.font(.caption2).foregroundStyle(.secondary)
      if counts.isEmpty { Text("No activity recorded").font(.caption).foregroundStyle(.secondary) }
      ForEach(counts) { m in
        HStack {
          Text(m.model).lineLimit(1).truncationMode(.middle)
          Spacer()
          Text(m.count.formatted() + (provider == .agy ? "" : "  ·  " + m.tokens.formatted()))
            .monospacedDigit()
        }.font(.callout)
      }
    }.padding(11).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 13))
      .overlay(RoundedRectangle(cornerRadius: 13).stroke(.secondary.opacity(0.14)))
  }
}
struct DevicePicker: View {
  @ObservedObject var feed: Feed
  @Binding var machine: String
  var body: some View {
    Menu {
      Button("All Macs") { machine = "" }
      ForEach(feed.machines) { m in Button(m.device.name) { machine = m.id } }
    } label: {
      Text(feed.machines.first { $0.id == machine }?.device.name ?? "All Macs")
    }.fixedSize().controlSize(.small)
  }
}
struct QuotaControls: View {
  @ObservedObject var feed: Feed
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Notify when quota falls to").font(.headline)
      HStack(spacing: 25) {
        ForEach([50, 25, 10], id: \.self) { n in
          Toggle(
            "\(n)%",
            isOn: Binding(
              get: { feed.levels.contains(n) },
              set: { v in
                feed.levels = ([50, 25, 10]).filter { $0 == n ? v : feed.levels.contains($0) }
              }))
        }
      }
      Text(
        "Once per quota window on this Mac. Readings older than 15 minutes won’t trigger an alert."
      ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }
}
