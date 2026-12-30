import ServiceManagement
import SwiftUI

typealias LocalState<T> = SwiftUI.State<T>

let accent = Color(red: 0.17, green: 0.52, blue: 0.94)
let caution = Color(
  nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      ? .systemOrange : NSColor(red: 0.65, green: 0.29, blue: 0.01, alpha: 1)
  })
let green = Color(red: 0.04, green: 0.64, blue: 0.46)
func link(_ id: String) -> URL { URL(string: "codex://threads/" + id)! }
func copyValue(_ value: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(value, forType: .string)
}
final class Feed: ObservableObject {
  @Published var showHealth = (UserDefaults.standard.object(forKey: "showHealth") as? Bool) ?? true
  {
    didSet {
      UserDefaults.standard.set(showHealth, forKey: "showHealth")
      update?(warning.isEmpty ? live.count : -1)
    }
  }
  let reader = UsageReader()
  var askedAt = 0.0
  var usageVisible = false
  var pendingOpen = false
  var lastInspection = 0.0
  @Published var verifying = false
  @Published var checks = ClaudeSchedule.saved
  @Published var autoClaude = UserDefaults.standard.bool(forKey: "autoClaude") {
    didSet {
      UserDefaults.standard.set(autoClaude, forKey: "autoClaude")
      if autoClaude {
        authorize()
        requestClaude()
      }
    }
  }
  @Published var desktopRefresh = DesktopAccess.enabled {
    didSet {
      UserDefaults.standard.set(desktopRefresh, forKey: "desktopQuotaRefresh")
      if desktopRefresh { DesktopAccess.requestPermission() }
      lastDesktopCheck = 0
    }
  }
  var lastDesktopCheck = 0.0
  @Published var desktopStatus = ""
  var ownsClaude: Bool {
    guard let pair, !pair.peers.isEmpty else { return true }
    return pair.peers.contains { $0.alias != nil }
  }
  func requestClaude(force: Bool = false) {
    if autoClaude {
      if ownsClaude {
        pendingOpen = true
      } else {
        askedAt = Date().timeIntervalSince1970
        lastWrite = 0
        refresh()
      }
    }
    if force || pendingOpen { refreshUsage(force: force) }
  }
  var claudeStatus: String {
    if ownsClaude && desktopRefresh { return desktopStatus }
    if !autoClaude { return "Manual · Run /usage in Claude Code to refresh." }
    if !ownsClaude {
      if paused || remote.allSatisfy({ $0.health == nil }) { return "Waiting for paired Mac" }
      if remote.contains(where: { $0.health != nil && $0.claudeCacheOnly == true }) {
        return "Cache only · Automatic checks paused on paired Mac"
      }
      return "Auto · Shared by paired Mac"
    }
    if verifying { return "Verifying Claude Code compatibility…" }
    let name = checks.version.map { "Claude Code " + $0 } ?? "Claude Code"
    switch checks.outcome {
    case .unsupported:
      return checks.version == nil
        ? "Paused · Check Claude Code installation and compatibility"
        : name + " · Incompatible command or report"
    case .unsafe:
      return name + " · Cache only · Zero usage unverified. Run /usage in Claude Code for a fresh reading."
    case .unavailable:
      return "Unavailable · Retrying after "
        + Date(timeIntervalSince1970: checks.retryAfter).formatted(date: .omitted, time: .shortened)
    case .verified: return name + " · Verified · 0 tokens · Every 5 min"
    case nil: return "Checking Claude quota…"
    }
  }
  @Published var localUsage: UsageReport?
  @Published var reading = false
  var lastRead = 0.0
  var thresholds =
    (try? JSONDecoder().decode(
      ThresholdLog.self, from: UserDefaults.standard.data(forKey: "quota-sent") ?? Data()))
    ?? ThresholdLog()
  @Published var levels = UserDefaults.standard.array(forKey: "quota-levels") as? [Int] ?? [] {
    didSet {
      UserDefaults.standard.set(levels, forKey: "quota-levels")
      authorize()
    }
  }
  var pair = Pairing.load()
  @Published var computerName: String?
  var localRows = [Run]()
  var lastWrite: Double = 0
  var alerts = [String: AlertState]()
  @Published var remote = [Machine]()
  @Published var paused = false
  @Published var notice = ""
  @Published var syncError = ""
  @Published var policy =
    (try? JSONDecoder().decode(
      AlertPolicy.self, from: UserDefaults.standard.data(forKey: "alerts") ?? Data()))
    ?? AlertPolicy()
  {
    didSet {
      guard policy != oldValue else { return }
      UserDefaults.standard.set(try? JSONEncoder().encode(policy), forKey: "alerts")
      alerts.removeAll()
      authorize()
    }
  }
  @Published var health = Health()
  @Published var resources: Resources?
  @Published var shareResourceApps = UserDefaults.standard.bool(forKey: "shareResourceApps") {
    didSet {
      UserDefaults.standard.set(shareResourceApps, forKey: "shareResourceApps")
      lastWrite = 0
      refresh()
    }
  }
  private let sampler = ResourceSampler()
  private var sampling = false
  func refreshResources() {
    guard !sampling else { return }
    sampling = true
    DispatchQueue.global(qos: .utility).async { [self] in
      let sample = sampler.sample()
      DispatchQueue.main.async {
        self.resources = sample
        self.sampling = false
      }
    }
  }
  @Published var rows = [Run]()
  @Published var titles = [String: String]()
  @Published var warning = ""
  @Published var now = Date()
  var live: [Run] { rows.filter(\.live) }
  var history: [Run] { rows.filter { !$0.live } }
  let index = TitleIndex()
  var busy = false
  var update: ((Int) -> Void)?
  func refresh() {
    guard !busy else { return }
    busy = true
    let readName = pair != nil && pair?.local.followComputerName != false
    DispatchQueue.global(qos: .utility).async {
      let data = Result { try scan().filter(ClaudeRefresh.visible) }
      let name = readName ? ComputerName.current() : nil
      let titles = self.index.read()
      DispatchQueue.main.async {
        self.busy = false
        if self.computerName != name { self.computerName = name }
        self.now = Date()
        if self.titles != titles { self.titles = titles }
        switch data {
        case .success(let list):
          self.localRows = list
          self.synchronize()
          if !self.warning.isEmpty { self.warning = "" }
          self.update?(self.live.count)
        case .failure:
          self.warning = "Couldn’t refresh. Showing the last known state."
          self.update?(-1)
        }
      }
    }
  }
}
struct Job: View {
  let run: Run
  let now: Double
  @Binding var selected: String?
  var expanded: Bool { selected == run.id }
  @LocalState private var hover = false
  var tint: Color {
    if run.live {
      return run.state == "Waiting" ? .orange : run.state == "Idle" ? .secondary : green
    }
    if let code = run.code { return code == 0 ? green : .red }
    return .secondary
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button {
        withAnimation(.easeOut(duration: 0.15)) { selected = expanded ? nil : run.id }
      } label: {
        HStack(spacing: 10) {
          Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 4) {
            Text(run.label).font(.body.weight(.medium)).lineLimit(expanded ? nil : 2)
              .multilineTextAlignment(.leading)
            HStack(spacing: 4) {
              if run.parentID != nil || run.childID != nil {
                Image(systemName: "arrow.turn.down.right")
              }
              Text(run.engine.rawValue)
              Text("· " + run.status).fixedSize()
              if let parent = run.parentLabel {
                Text("· via " + parent).foregroundStyle(.secondary).lineLimit(1)
              }
            }.font(.callout).foregroundStyle(.secondary).lineLimit(1)
            if let end = run.end {
              Text(Date(timeIntervalSince1970: end).formatted(date: .abbreviated, time: .shortened))
                .font(.caption2).foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 0)

          Text(run.pid == 0 ? "" : run.duration(now)).monospacedDigit().font(.caption)
            .foregroundStyle(.secondary)
          Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption2)
            .foregroundStyle(.secondary)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if expanded {
        Divider()
        Text(run.evidence).font(.caption.weight(.medium))
        if let label = run.parentLabel { Text("Parent · " + label).font(.caption) }
        if run.pid > 0 {
          Text(
            "PID " + String(run.pid) + "  ·  "
              + (run.model ?? (run.path.isEmpty ? "Remote" : "Model unspecified"))
          )
          .textSelection(.enabled)
        }
        if run.origin?.contains(" job:") != true,
          let value = run.origin?.split(separator: ":").last, let id = valid(String(value))
        {
          Button("Copy parent session ID") { copyValue(id) }.controlSize(.small)
        }
        Text(
          (run.pid == 0 ? "Activity from " : "Started ")
            + Date(timeIntervalSince1970: run.start).formatted(date: .abbreviated, time: .standard)
        ).foregroundStyle(.secondary)
        Text((run.path as NSString).abbreviatingWithTildeInPath).lineLimit(3).truncationMode(
          .middle
        ).textSelection(.enabled)
        HStack {
          if !run.path.isEmpty {
            Button("Folder") { NSWorkspace.shared.open(URL(fileURLWithPath: run.path)) }.disabled(
              !fm.fileExists(atPath: run.path))
          }
          if let report = run.report {
            Button("Reveal report") {
              NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: report)])
            }.disabled(!fm.fileExists(atPath: report)).help(report)
          }
          if let id = valid(run.thread) { Button("Copy thread ID") { copyValue(id) } }
        }.controlSize(.small)
      }
    }.padding(11).background(
      Color.primary.opacity(expanded ? 0.075 : hover ? 0.065 : 0),
      in: RoundedRectangle(cornerRadius: 11)
    ).padding(.leading, run.parentID == nil ? 0 : 18).onHover { hover = $0 }
  }
}
let backgroundHelp = "Counts headless jobs and supported subagents. Open chats alone do not count."
func backgroundCount(_ count: Int) -> String {
  "\(count) background " + (count == 1 ? "agent" : "agents")
}

struct Panel: View {
  @ObservedObject var updater = Updates.shared
  @ObservedObject var feed: Feed
  @LocalState var history = false
  @LocalState var selected: String? = nil
  @LocalState private var query = ""
  @LocalState var page: Page = .agents
  @LocalState var showFilters = false
  @LocalState private var message = ""
  @LocalState private var provider = ""
  @LocalState private var project = ""
  @LocalState private var conversation = ""
  @LocalState private var machine = ""
  func groupID(_ run: Run) -> String { feed.machine(run) + "|" + run.group }
  func scoped(_ values: [Run]) -> [Run] {
    values.filter { machine.isEmpty || feed.machine($0) == machine }
  }
  var filtered: Bool {
    !provider.isEmpty || !project.isEmpty || !conversation.isEmpty || !query.isEmpty
  }
  var rows: [Run] {
    scoped(history ? feed.history : feed.live).filter { r in
      r.matches(provider, project, conversation)
        && (query.isEmpty
          || [
            r.label, r.path, groupName(r.group, feed.titles), r.status, String(r.pid),
            r.engine.rawValue, r.parentLabel ?? "", r.group,
          ].joined(separator: " ").localizedCaseInsensitiveContains(query))
    }
  }
  var groups: [String] {
    var seen = Set<String>()
    return rows.sorted { feed.machine($0) < feed.machine($1) }.map { groupID($0) }.filter {
      seen.insert($0).inserted
    }
  }
  func reset() {
    provider = ""
    project = ""
    conversation = ""
    query = ""
  }
  var filters: some View {
    HStack(spacing: 6) {
      Menu {
        Button("All providers") { provider = "" }
        ForEach(Provider.allCases, id: \.rawValue) { kind in
          Button(kind.rawValue) { provider = kind.rawValue }
        }
      } label: {
        Text(provider.isEmpty ? "Provider" : provider)
      }
      Menu {
        Button("All projects") { project = "" }
        ForEach(
          Array(Set(feed.rows.map { $0.projectKey })).filter { !$0.isEmpty }.sorted(), id: \.self
        ) { key in
          Button((key as NSString).abbreviatingWithTildeInPath) { project = key }
        }
      } label: {
        Text(project.isEmpty ? "Project" : (project as NSString).lastPathComponent)
      }
      Menu {
        Button("All conversations") { conversation = "" }
        ForEach(Array(Set(feed.rows.map { $0.group })).sorted(), id: \.self) { key in
          Button(groupName(key, feed.titles)) { conversation = key.isEmpty ? "_unknown" : key }
        }
      } label: {
        Text(
          conversation.isEmpty
            ? "Conversation"
            : groupName(conversation == "_unknown" ? "" : conversation, feed.titles))
      }
      if filtered {
        Button {
          reset()
        } label: {
          Image(systemName: "xmark.circle.fill")
        }.buttonStyle(.plain).help("Clear filters")
      }
    }.lineLimit(1).menuStyle(.borderedButton).controlSize(.small).padding(.horizontal, 16).padding(
      .top, 10)
  }
  func heading(_ group: String) -> some View {
    let key = String(group.drop(while: { $0 != "|" }).dropFirst())
    let device = feed.machines.first { group.hasPrefix($0.id + "|") }
    return HStack(spacing: 7) {
      Image(systemName: key.isEmpty ? "link.badge.plus" : "bubble.left.and.bubble.right")
        .foregroundStyle(.secondary)
      VStack(alignment: .leading, spacing: 3) {
        Text(groupName(key, feed.titles)).font(.headline).lineLimit(1).help(
          groupName(key, feed.titles))
        if let device {
          Text(device.device.name).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            .truncationMode(.middle).help(device.device.name)
        }
      }
      Spacer(minLength: 4)
      if valid(key) != nil && (device?.id == feed.pair?.local.id || feed.titles[key] != nil) {
        Button {
          if !NSWorkspace.shared.open(link(key)) {
            copyValue(key)
            message = "Couldn’t open Codex. Thread ID copied."
          }
        } label: {
          HStack(spacing: 3) {
            Text("Codex")
            Image(systemName: "arrow.up.right")
          }.font(.caption.weight(.medium)).foregroundStyle(accent)
        }.buttonStyle(.plain).help("Open conversation in Codex")
      }
    }.padding(.horizontal, 3).padding(.top, 6)
  }
  var onlineSummary: String {
    guard feed.pair != nil else { return "This Mac" }
    if feed.paused { return "Sharing paused" }
    let count = feed.machines.filter { $0.health != nil }.count
    return count == 1 ? "1 Mac online" : "\(count) Macs online"
  }
  var filterCount: Int { [provider, project, conversation, query].filter { !$0.isEmpty }.count }
  var panelHeight: CGFloat {
    let cap = min(690, (NSScreen.main?.visibleFrame.height ?? 760) - 54)
    guard page == .agents else { return min(cap, page == .usage ? 620 : 644) }
    let content = 236 + groups.count * 54 + rows.count * (history ? 88 : 70)
    return min(
      cap, CGFloat(max(386, content) + (showFilters ? 82 : 0) + (selected == nil ? 0 : 155)))
  }
  @ViewBuilder var footer: some View {
    HStack(spacing: 12) {
      Button {
        PreferencesWindow.shared.show(feed)
      } label: {
        Label("Settings", systemImage: "gearshape")
      }
      .keyboardShortcut(",", modifiers: .command)
      Spacer()
      let pressure = feed.summary.pressure
      if page != .macs && (pressure == .warning || pressure == .critical) {
        Button {
          machine = ""
          page = .macs
        } label: {
          Label("Memory · " + pressure.rawValue, systemImage: pressure.symbol)
            .foregroundStyle(pressure == .critical ? Color.red : caution)
        }.help("Show affected Macs")
      } else {
        Text(
          feed.paused
            ? "Sharing paused" : "Updated " + feed.now.formatted(date: .omitted, time: .shortened)
        )
        .foregroundStyle(.secondary).monospacedDigit()
      }
      Spacer()
      Button {
        NSApp.terminate(nil)
      } label: {
        Label("Quit", systemImage: "power")
      }
    }.font(.callout).buttonStyle(.plain).padding(.horizontal, 20).padding(.vertical, 13)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 11) {
        Image(systemName: "point.3.connected.trianglepath.dotted").font(
          .system(size: 16, weight: .medium)
        ).foregroundStyle(.white).frame(width: 30, height: 30).background(
          LinearGradient(
            colors: [accent, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 9))
        HStack {
          Text("AgentLineage").font(.system(size: 17, weight: .bold))
          Spacer()
          Text(backgroundCount(feed.live.count) + " · " + onlineSummary)
            .foregroundStyle(.secondary).font(.callout).help(backgroundHelp)
            .lineLimit(1).minimumScaleFactor(0.9)
        }
        Button {
          feed.refresh()
          if page == .usage { feed.requestClaude(force: true) }
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("Refresh")
      }.buttonStyle(.borderless).padding(15)
      if let release = updater.offer {
        HStack(spacing: 9) {
          Image(systemName: "arrow.up.circle.fill").foregroundStyle(Color.blue).font(.title3)
          VStack(alignment: .leading, spacing: 2) {
            Text("Update available · v" + release.version).font(.headline)
            Text(
              updater.busy || updater.manual || updater.automatic
                ? updater.status : "Only the menu app will restart."
            )
            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
          }
          Spacer()
          Button("Install now") { updater.installNow() }.buttonStyle(.borderedProminent)
            .disabled(updater.busy || updater.manual)
            .help("Install on this Mac without waiting for the paired delay")
        }.padding(10).background(Color.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
          .padding(.horizontal, 15).padding(.bottom, 10)
      }
      Pages(page: $page)
      Divider()
      if page == .usage {
        UsagePanel(feed: feed, machine: $machine).onAppear { feed.usageVisible = true }.onDisappear
        { feed.usageVisible = false }
      } else if page == .macs {
        if feed.pair != nil {
          FleetView(
            showAgents: {
              page = .agents
              history = false
              reset()
            }, feed: feed, machine: $machine)
        } else {
          ScrollView {
            HealthView(
              health: feed.health,
              gpu: feed.resources.flatMap {
                $0.fresh(feed.now.timeIntervalSince1970) ? $0.gpu : nil
              })
            if let detail = feed.resources, detail.fresh(feed.now.timeIntervalSince1970) {
              ResourcePanel(data: detail, cpu: feed.health.cpu, history: feed.health.samples)
            }
            LocalUpdateRow(receiver: false, now: feed.now)
            Text("This Mac · No peers paired").foregroundStyle(.secondary)
          }
        }
      } else {
        HStack(spacing: 10) {
          Picker("Agent status", selection: $history) {
            Text("Live  \(scoped(feed.live).count)").tag(false)
            Text("History  \(scoped(feed.history).count)").tag(true)
          }.labelsHidden().pickerStyle(.segmented).fixedSize()
            .onChange(of: history) { _, _ in
              query = ""
              selected = nil
            }
          Spacer(minLength: 0)
          if feed.pair != nil { DevicePicker(feed: feed, machine: $machine) }
          Button {
            showFilters.toggle()
          } label: {
            HStack(spacing: 4) {
              Image(
                systemName: showFilters || filtered
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
              Text(filtered ? "Filter (\(filterCount))" : "Filter")
            }.foregroundStyle(showFilters || filtered ? Color.accentColor : Color.primary)
          }.buttonStyle(.plain).fixedSize().help("Search and filter agents")
        }.padding(.horizontal, 16).padding(.vertical, 12)
        if showFilters {
          filters
          TextField("Search tasks, threads or process IDs", text: $query).textFieldStyle(
            .roundedBorder
          ).padding(.horizontal, 16).padding(.top, 10)
        }
        if rows.isEmpty {
          VStack(spacing: 10) {
            if filtered { Button("Clear filters") { reset() } }
            Image(systemName: filtered ? "magnifyingglass" : history ? "clock" : "moon.zzz")
              .font(.system(size: 31, weight: .light)).foregroundStyle(.secondary)
            Text(
              filtered
                ? "No matches" : history ? "No recent jobs" : "No live jobs reported"
            ).font(.headline)
            Text(
              filtered
                ? "Change the filters or clear your search."
                : history
                  ? "Finished jobs will appear here for seven days."
                  : "New headless jobs appear here automatically."
            ).foregroundStyle(.secondary).font(.callout)
            if !history && !filtered, let last = scoped(feed.history).first {
              Button("View latest · " + last.label) { history = true }.buttonStyle(.link).lineLimit(
                1
              ).padding(.top, 6)
            }
          }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView {
            LazyVStack(spacing: 2) {
              ForEach(groups, id: \.self) { key in
                Divider().padding(.vertical, 5)
                heading(key).padding(.bottom, 4)
                ForEach(rows.filter { groupID($0) == key }) { row in
                  Job(run: row, now: feed.now.timeIntervalSince1970, selected: $selected)
                }
              }
            }.padding(.horizontal, 16).padding(.bottom, 10)
          }
        }
      }
      if !feed.syncError.isEmpty { Text(feed.syncError).foregroundStyle(.orange) }
      if !feed.warning.isEmpty || !message.isEmpty {
        Text(feed.warning.isEmpty ? message : feed.warning).font(.caption).foregroundStyle(.orange)
          .padding(8).onTapGesture { message = "" }
      }
      Divider()
      footer
    }.frame(width: 464, height: panelHeight)
  }
}
