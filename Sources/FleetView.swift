import SwiftUI
import UserNotifications

struct Machine: Identifiable {
  let device: Device
  let health: Health?
  let time: Double?
  let jobs: [Run]
  var usage: UsageReport? = nil
  var resources: Resources? = nil
  var appUpdate: MacUpdate? = nil
  var id: String { device.id }
  var count: Int { jobs.filter { $0.live }.count }
  var detail: String {
    device.name + " · " + (health.map { String(count) + " live · " + $0.summary } ?? "Offline")
  }
}

extension Feed {
  var machines: [Machine] {
    guard let pair else { return [] }
    return [
      Machine(device: pair.local, health: health, time: nil, jobs: localRows, resources: resources)
    ] + remote
  }
  var summary: Health {
    let available = machines.compactMap { $0.health }
    let order: [Pressure] = [.unknown, .normal, .warning, .critical]
    guard !available.isEmpty else { return health }
    return Health(
      cpu: available.compactMap { $0.cpu }.max(),
      pressure: order.last(where: { p in available.contains { $0.pressure == p } }) ?? .unknown)
  }
  func machine(_ run: Run) -> String {
    remote.first { run.id.hasPrefix($0.id + ":") }?.id ?? pair?.local.id ?? ""
  }
  func synchronize() {
    let time = now.timeIntervalSince1970
    if let pair {
      let active = pair.enabled
      paused = !active
      if active && (time - lastWrite >= 2 || time < lastWrite) {
        do {
          var snapshot = Snapshot(pair.local, health, localRows, at: time, usage: localUsage)
          if let resources, resources.fresh(time), resources.valid {
            snapshot.resources = resources.shared(includeApps: shareResourceApps)
          }
          snapshot.appUpdate = Updates.shared.summary(receiver: !ownsClaude)
          snapshot.installIntent = Updates.shared.intent
          if !ownsClaude && autoClaude { snapshot.claudeRequest = askedAt }
          try snapshot.save(pair.local)
          lastWrite = time
          syncError = ""
        } catch { syncError = "Couldn’t save this Mac’s snapshot." }
      }
      remote = pair.peers.map { d in
        let s = active ? Snapshot.read(d) : nil
        if ownsClaude, autoClaude, let t = s?.claudeRequest, s?.fresh(time) == true,
          (0...30).contains(time - t), t > askedAt
        {
          askedAt = t
          pendingOpen = true
        }
        return Machine(
          device: d, health: s?.fresh(time) == true ? s?.health : nil, time: s?.time,
          jobs: s?.rows(d, at: time) ?? [], usage: s?.usage, resources: s?.resources,
          appUpdate: s?.appUpdate)
      }
    }
    warnUsage()
    let combined = localRows + remote.flatMap { $0.jobs }
    if rows != combined { rows = combined }
    let localName = pair?.local.name ?? "This Mac"
    evaluate("local", localName, health, time)
    if !paused {
      for m in remote {
        let key = "peer." + m.id
        if let h = m.health, let sample = m.time {
          if alerts[key]?.last != sample { evaluate(key, m.device.name, h, sample) }
        } else {
          evaluate(key, m.device.name, nil, time)
        }
      }
    }
  }
  func evaluate(_ id: String, _ name: String, _ health: Health?, _ time: Double) {
    let events = alerts[id, default: AlertState()].check(health, policy, time)
    for event in events {
      let content = UNMutableNotificationContent()
      content.title = name
      content.body = event
      let request = UNNotificationRequest(
        identifier: UUID().uuidString, content: content, trigger: nil)
      UNUserNotificationCenter.current().add(request) { [weak self] error in
        if error != nil {
          DispatchQueue.main.async {
            self?.notice = "Check notification permissions in System Settings."
          }
        }
      }
    }
  }
  func authorize() {
    guard autoClaude || !levels.isEmpty || policy.cpu || policy.memory || policy.offline else {
      notice = ""
      return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) {
      [weak self] allowed, _ in
      DispatchQueue.main.async {
        self?.notice = allowed ? "" : "Allow AgentLineage notifications in System Settings."
      }
    }
  }
  func setPaused(_ value: Bool) {
    do {
      if value {
        try Data().write(to: Pairing.pause, options: .atomic)
      } else {
        try fm.removeItem(at: Pairing.pause)
      }
      alerts.removeAll()
      lastWrite = 0
      refresh()
    } catch { syncError = "Couldn’t change sharing. Check pairing.json." }
  }
}
struct FleetView: View {
  @ObservedObject var feed: Feed
  @Binding var machine: String
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Menu {
          Button("All Macs") { machine = "" }
          ForEach(feed.machines) { m in Button(m.device.name) { machine = m.id } }
        } label: {
          Text(feed.machines.first { $0.id == machine }?.device.name ?? "All Macs")
        }
        .fixedSize().controlSize(.small)
        Spacer()
        Text(feed.paused ? "Sharing paused" : "Menu bar · peak CPU & highest pressure").font(
          .caption
        ).foregroundStyle(.secondary)
      }.padding(.horizontal, 16).padding(.vertical, 8)
      let list = feed.machines.filter { machine.isEmpty || $0.id == machine }
      ScrollView {
        VStack(spacing: 0) {
          ForEach(list) { m in
            HStack(spacing: 7) {
              Circle().fill(m.health == nil ? Color.secondary : green).frame(width: 7, height: 7)
              Text(m.device.name).fontWeight(.semibold).lineLimit(1)
              if m.health != nil { Text("\(m.count) live").foregroundStyle(.secondary) }
              Spacer()
              Text(syncLabel(m)).foregroundStyle(.secondary).monospacedDigit()
            }.font(.callout).padding(.horizontal, 20).padding(.top, 8)
            if let h = m.health {
              HealthView(health: h)
              HStack {
                ForEach(Provider.allCases, id: \.rawValue) { p in
                  Text(
                    p.rawValue + " · " + String(m.jobs.filter { $0.live && $0.engine == p }.count)
                  ).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(m.jobs.filter { !$0.live }.count) + " recent").font(.caption)
                  .foregroundStyle(.secondary)
              }.padding(.horizontal, 20).padding(.bottom, 9)
              if let detail = m.resources, detail.fresh(feed.now.timeIntervalSince1970) {
                ResourcePanel(data: detail, cpu: h.cpu, history: h.samples)
              }
            } else {
              Spacer().frame(height: 10)
            }
            if m.id == feed.pair?.local.id {
              LocalUpdateRow(receiver: !feed.ownsClaude, now: feed.now)
            } else if let update = m.appUpdate {
              MacUpdateRow(info: update, now: feed.now, stale: m.health == nil)
            } else if m.health != nil {
              Text("AgentLineage version and updates unavailable on this peer")
                .font(.caption).foregroundStyle(.secondary).padding(.bottom, 12)
            }
            Divider()
          }
        }
      }.frame(maxHeight: .infinity)
    }
  }
  func syncLabel(_ m: Machine) -> String {
    if m.id == feed.pair?.local.id { return "This Mac" }
    if feed.paused { return "Paused" }
    guard let t = m.time else { return "Awaiting sync" }
    let age = max(0, feed.now.timeIntervalSince1970 - t)
    if m.health != nil { return "Synced \(Int(age))s ago" }
    return "Offline · "
      + Date(timeIntervalSince1970: t).formatted(.relative(presentation: .numeric))
  }
}
struct AlertView: View {
  @ObservedObject var feed: Feed
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text("Notifications on this Mac").font(.headline)
      Toggle("Sustained CPU usage", isOn: $feed.policy.cpu)
      HStack {
        Picker("At least", selection: $feed.policy.threshold) {
          ForEach([70, 75, 80, 85, 90, 95, 100], id: \.self) { Text("\($0)%") }
        }
        Picker("For", selection: $feed.policy.seconds) {
          ForEach([15, 30, 60, 120, 300], id: \.self) { Text("\($0) sec") }
        }
      }.disabled(!feed.policy.cpu)
      Toggle("Critical memory pressure", isOn: $feed.policy.memory)
      if feed.pair != nil {
        Toggle("Mac offline for 30 seconds or back online", isOn: $feed.policy.offline)
        Divider()
        Toggle(
          "Share with paired Macs over Tailscale",
          isOn: Binding(get: { !feed.paused }, set: feed.setPaused))
        Text(
          "Shares system load, temperatures, memory, uptime, task labels, project names, session IDs, usage summaries, app versions and update timing. Each Mac checks alerts independently."
        ).foregroundStyle(.secondary).font(.caption).fixedSize(horizontal: false, vertical: true)
        Toggle("Share top app names and resource usage", isOn: $feed.shareResourceApps)
        Text(
          "Sends up to five names per category to paired Macs. No command arguments or file paths."
        ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      if !feed.notice.isEmpty { Text(feed.notice).foregroundStyle(.orange).font(.caption) }
    }
  }
}

struct LocalUpdateRow: View {
  @ObservedObject private var updater = Updates.shared
  let receiver: Bool
  let now: Date
  var body: some View {
    MacUpdateRow(info: updater.summary(receiver: receiver), now: now, stale: false)
  }
}

struct MacUpdateRow: View {
  let info: MacUpdate
  let now: Date
  let stale: Bool
  private func time(_ stamp: Double) -> String {
    let date = Date(timeIntervalSince1970: stamp)
    return date.formatted(
      date: Calendar.current.isDate(date, inSameDayAs: now) ? .omitted : .abbreviated,
      time: .shortened)
  }
  private var state: (String, String, Color) {
    if stale { return ("Last known", "clock", .secondary) }
    let target = info.target.map { "v" + $0 + " · " } ?? ""
    switch info.phase {
    case .unchecked: return ("Not checked", "clock", .secondary)
    case .current: return ("Up to date", "checkmark.circle.fill", green)
    case .checking: return ("Checking…", "arrow.triangle.2.circlepath", accent)
    case .available: return (target + "Available", "arrow.down.circle", accent)
    case .pending: return (target + "Install pending", "hourglass", accent)
    case .scheduled: return (target + "Scheduled", "clock.fill", accent)
    case .installing: return (target + "Updating…", "arrow.down.circle.fill", accent)
    case .retry: return ("Update error", "exclamationmark.triangle", .orange)
    case .blocked: return (target + "Blocked", "exclamationmark.triangle", .orange)
    }
  }
  private var timing: String {
    if stale || info.phase == .checking || info.phase == .installing { return "" }
    if let after = info.installAfter { return "Install after " + time(after) }
    if info.phase == .pending { return "Waiting to install" }
    if info.phase == .available { return "Manual install" }
    guard let next = info.nextCheck else { return "Auto-checks off" }
    let label = info.phase == .retry ? "Retry" : "Next check"
    return label + (next <= now.timeIntervalSince1970 ? " due" : " " + time(next))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Text("AgentLineage v" + info.version).fontWeight(.medium)
        Spacer()
        Label(state.0, systemImage: state.1).foregroundStyle(state.2)
      }
      HStack(alignment: .top) {
        Text(info.checked.map { "Last checked " + time($0) } ?? "No successful check")
        Spacer()
        Text(timing).multilineTextAlignment(.trailing)
      }.foregroundStyle(.secondary).monospacedDigit()
    }.font(.caption).padding(.horizontal, 10).padding(.vertical, 8)
      .background(Color.secondary.opacity(0.075), in: RoundedRectangle(cornerRadius: 8))
      .padding(.horizontal, 18).padding(.bottom, 12).accessibilityElement(children: .combine)
  }
}
