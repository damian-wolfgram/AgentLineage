import SwiftUI
import UserNotifications

enum Page: String, CaseIterable {
  case agents = "Background Agents"
  case macs = "Macs"
  case usage = "Usage"
  var icon: String {
    switch self {
    case .agents: return "point.3.connected.trianglepath.dotted"
    case .macs: return "desktopcomputer"
    case .usage: return "chart.bar.fill"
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
            .frame(minWidth: p == .agents ? 166 : 0)
            .background(
              page == p ? accent.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).help(p == .agents ? backgroundHelp : p.rawValue)
          .accessibilityAddTraits(page == p ? .isSelected : [])
      }
    }.padding(4).background(Color.secondary.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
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
    let desktop = desktopRefresh && ownsClaude
    let readDesktop = desktop && (clock - lastDesktopCheck >= 300 || clock < lastDesktopCheck)
    if readDesktop { lastDesktopCheck = clock }
    let inspect =
      autoClaude && ownsClaude && !desktop
      && (clock - lastInspection >= 30 || pendingOpen || force
        || schedule.due(now: clock, opened: false))
    let binary = inspect ? ClaudeBinary.installed() : nil
    if inspect { lastInspection = clock }
    let check =
      inspect && schedule.needsCheck(binary?.identity ?? "absent", now: clock, opened: pendingOpen)
    verifying = check
    pendingOpen = false
    guard readDesktop || check || force || clock - lastRead > 60 || clock < lastRead else { return }
    lastRead = clock
    reading = true
    let id = pair?.local.id ?? "local"
    DispatchQueue.global(qos: .utility).async { [self] in
      let desktopResult = readDesktop ? DesktopAccess.refresh() : nil
      let outcome = check ? ClaudeRefresh.check(binary, schedule: schedule) : nil
      let report = self.reader.read(id, force: force)
      DispatchQueue.main.async { [self] in
        if let desktopResult {
          // Retry a missed window promptly. Successful checks retain the five-minute cadence.
          if !desktopResult.hasPrefix("Claude Desktop · Updated") {
            self.lastDesktopCheck = clock - 270
          }
          self.desktopStatus = desktopResult
          UserDefaults.standard.set(desktopResult, forKey: "desktopQuotaStatus")
          UserDefaults.standard.set(clock, forKey: "desktopQuotaAttempt")
        }
        if let outcome {
          self.verifying = false
          let notify = self.checks.finish(outcome, now: clock)
          self.checks.save()
          if notify && self.autoClaude && outcome.diagnostic != .cachePending {
            let content = UNMutableNotificationContent()
            content.title = outcome.outcome == .unavailable ? "Claude quota refresh delayed" : "Claude quota refresh paused"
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
        if self.checks.reconcileCache(report.budgets, now: Date().timeIntervalSince1970) {
          self.checks.save()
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
          "Quotas apply across devices. Today’s counts include cached tokens since local midnight."
        ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.padding(.horizontal, 16).padding(.vertical, 8)
    }.onAppear { feed.requestClaude() }
  }
}
struct UsageCard: View {
  let provider: Provider, report: UsageReport, time: Double, status: String
  @LocalState private var expanded = false
  var body: some View {
    let limits = report.budgets.filter { $0.provider == provider }
    let counts = report.counts.filter { $0.provider == provider }
    let first = Budget.headline(limits, now: time)
    let multiple = Set(limits.map { $0.account }).count > 1
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text(provider.rawValue).font(.headline)
        Spacer()
        if let first {
          Text(first.fresh(time) ? "\(percent(first)) left" : "Last seen · " + percent(first))
            .font(.title3.weight(.semibold)).foregroundStyle(color(first)).monospacedDigit()
        } else {
          Text("Quota unavailable").foregroundStyle(.secondary)
        }
      }
      if let first {
        meter(first, multiple: multiple)
      }
      if first?.desktop == true {
        Text(first?.automaticDesktop == true ? "Claude Desktop · Automatic" : "Claude Desktop · Manual reading").font(.callout).foregroundStyle(.secondary)
      }
      if limits.contains(where: { !$0.fresh(time) }) {
        Label("Some readings are stale", systemImage: "clock").foregroundStyle(.secondary).font(
          .callout)
      }
      if provider == .claude
        && (limits.isEmpty || status.contains("Paused") || status.contains("Stopped")
          || status.contains("Unavailable") || status.contains("Cache only"))
      {
        Text(status).font(.callout).foregroundStyle(.secondary)
      }
      DisclosureGroup(isExpanded: $expanded) {
        VStack(alignment: .leading, spacing: 9) {
          ForEach(limits.filter { $0.id != first?.id }) { q in
            HStack {
              Text(q.window).lineLimit(2)
              Spacer()
              Text(q.fresh(time) ? percent(q) + " left" : "Last seen · " + percent(q))
                .monospacedDigit()
            }.font(.callout.weight(.medium))
            meter(q, multiple: multiple, showWindow: false)
          }
          Divider()
          HStack {
            Text("TODAY").fontWeight(.medium)
            Spacer()
            Text(
              provider == .agy
                ? "Conversations"
                : provider == .codex ? "Reports  ·  Tokens" : "Responses  ·  Tokens")
          }.font(.callout).foregroundStyle(.secondary)
          if counts.isEmpty {
            Text("No activity recorded").font(.caption).foregroundStyle(.secondary)
          }
          ForEach(counts) { m in
            HStack {
              Text(m.model).lineLimit(1).truncationMode(.middle)
              Spacer()
              Text(m.count.formatted() + (provider == .agy ? "" : "  ·  " + m.tokens.formatted()))
                .monospacedDigit()
            }.font(.callout)
          }
        }.padding(.top, 8)
      } label: {
        Text(limits.count > 1 ? "Other limits and activity" : "Activity today").font(.callout)
      }
    }.padding(14).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 13))
  }
  func percent(_ q: Budget) -> String {
    q.left.formatted(.number.precision(.fractionLength(0...1))) + "%"
  }
  func color(_ q: Budget) -> Color {
    !q.fresh(time) ? .secondary : q.left <= 10 ? .red : q.left <= 25 ? caution : .primary
  }
  func meter(_ q: Budget, multiple: Bool, showWindow: Bool = true) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      GeometryReader { geo in
        Capsule().fill(Color.secondary.opacity(0.15)).overlay(alignment: .leading) {
          Capsule().fill(q.fresh(time) && q.left > 25 ? Color.accentColor : color(q))
            .frame(width: geo.size.width * q.left / 100)
        }
      }.frame(height: 6).accessibilityHidden(true)
      HStack(alignment: .firstTextBaseline) {
        let tag = multiple ? "Account " + String(q.account.prefix(4)) + " · " : ""
        Text(tag + (showWindow ? q.window + " · " : "") + "Resets in " + q.countdown(time))
          .help(Date(timeIntervalSince1970: q.reset).formatted())
        Spacer(minLength: 4)
        Text(q.age(time)).fixedSize()
          .help(Date(timeIntervalSince1970: q.sampled).formatted())
      }.font(.callout).foregroundStyle(.secondary)
    }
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
    }.lineLimit(1).truncationMode(.middle).controlSize(.regular).frame(
      maxWidth: machine.isEmpty ? 102 : 183
    ).help(feed.machines.first { $0.id == machine }?.device.name ?? "All Macs")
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
