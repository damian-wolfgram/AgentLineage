import ServiceManagement
import SwiftUI

typealias LocalState<T> = SwiftUI.State<T>

let accent = Color(red: 0.17, green: 0.52, blue: 0.94)
let green = Color(red: 0.04, green: 0.64, blue: 0.46)
func link(_ id: String) -> URL { URL(string: "codex://threads/" + id)! }
func copyValue(_ value: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(value, forType: .string)
}
final class Feed: ObservableObject {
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
    DispatchQueue.global(qos: .utility).async {
      let data = Result { try scan() }
      let titles = self.index.read()
      DispatchQueue.main.async {
        self.busy = false
        self.now = Date()
        if self.titles != titles { self.titles = titles }
        switch data {
        case .success(let list):
          if self.rows != list { self.rows = list }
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
          Circle().fill(tint).frame(width: 8, height: 8).padding(4).background(
            tint.opacity(0.12), in: Circle())
          VStack(alignment: .leading, spacing: 2) {
            Text(run.label).fontWeight(.medium).lineLimit(expanded ? nil : 2)
              .multilineTextAlignment(.leading)
            if let end = run.end {
              Text(Date(timeIntervalSince1970: end).formatted(date: .abbreviated, time: .shortened))
                .font(.caption2).foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 0)
          Text(run.status).font(.caption.weight(.medium)).foregroundStyle(tint)
          Text(run.duration(now)).monospacedDigit().font(.caption).foregroundStyle(.secondary)
          Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption2)
            .foregroundStyle(.secondary)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if expanded {
        Divider()
        Text(
          run.tracked
            ? (run.thread == nil ? "Launcher · Missing thread ID" : "Launcher · Captured thread ID")
            : (run.thread == nil
              ? "Discovered · Unknown origin" : "Discovered · Origin inferred from folder")
        ).font(.caption.weight(.medium))
        Text("PID \(String(run.pid))  ·  \(run.model ?? "Model unspecified")").textSelection(
          .enabled)
        Text(
          "Started "
            + Date(timeIntervalSince1970: run.start).formatted(date: .abbreviated, time: .standard)
        ).foregroundStyle(.secondary)
        Text((run.path as NSString).abbreviatingWithTildeInPath).lineLimit(3).truncationMode(
          .middle
        ).textSelection(.enabled)
        HStack {
          Button("Folder") { NSWorkspace.shared.open(URL(fileURLWithPath: run.path)) }.disabled(
            !fm.fileExists(atPath: run.path))
          if let report = run.report {
            Button("Reveal report") {
              NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: report)])
            }.disabled(!fm.fileExists(atPath: report)).help(report)
          }
          if let id = valid(run.thread) { Button("Copy thread ID") { copyValue(id) } }
        }.controlSize(.small)
      }
    }.padding(11).background(
      Color.primary.opacity(expanded ? 0.075 : hover ? 0.065 : 0.032),
      in: RoundedRectangle(cornerRadius: 11)
    ).onHover { hover = $0 }
  }
}
struct Panel: View {
  @ObservedObject var feed: Feed
  @LocalState var history = false
  @LocalState var selected: String? = nil
  @LocalState private var query = ""
  @LocalState private var settings = false
  @LocalState private var login = SMAppService.mainApp.status == .enabled
  @LocalState private var message = ""
  var rows: [Run] {
    (history ? feed.history : feed.live).filter { r in
      query.isEmpty
        || [r.label, r.path, feed.titles[r.thread ?? ""] ?? "", r.status, String(r.pid)].joined(
          separator: " "
        ).localizedCaseInsensitiveContains(query)
    }
  }
  var groups: [String] {
    var seen = Set<String>()
    return rows.map { $0.thread ?? "" }.filter { seen.insert($0).inserted }
  }
  func heading(_ key: String) -> some View {
    HStack(spacing: 7) {
      Image(systemName: key.isEmpty ? "link.badge.plus" : "bubble.left.and.bubble.right")
        .foregroundStyle(.secondary)
      Text(
        key.isEmpty ? "Unlinked sessions" : feed.titles[key] ?? "Codex · " + String(key.prefix(8))
      ).font(.callout.weight(.semibold)).lineLimit(1)
      Spacer(minLength: 4)
      if valid(key) != nil {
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
  var panelHeight: CGFloat {
    if settings { return 445 }
    if rows.isEmpty { return 324 }
    var total = 188 + groups.count * 32 + rows.count * (history ? 63 : 53)
    if selected != nil { total += 130 }
    if rows.count > 3 || !query.isEmpty { total += 40 }
    return CGFloat(min(510, total))
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 11) {
        Image(systemName: "point.3.connected.trianglepath.dotted").font(
          .system(size: 20, weight: .medium)
        ).foregroundStyle(.white).frame(width: 38, height: 38).background(
          LinearGradient(
            colors: [accent, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 11))
        VStack(alignment: .leading, spacing: 2) {
          Text("AgentLineage").font(.system(size: 17, weight: .bold))
          Text("Headless agent monitor").foregroundStyle(.secondary).font(.caption)
        }
        Spacer()
        Button {
          feed.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("Refresh")
        Button {
          settings.toggle()
        } label: {
          Image(systemName: settings ? "xmark.circle.fill" : "gearshape")
        }.help("Settings")
      }.buttonStyle(.borderless).padding(17)
      Divider()
      if settings {
        VStack(alignment: .leading, spacing: 16) {
          Text("Preferences").font(.headline)
          Toggle("Open at login", isOn: $login).onChange(of: login) { _, value in
            do {
              if value {
                try SMAppService.mainApp.register()
              } else {
                try SMAppService.mainApp.unregister()
              }
              if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
              }
            } catch { message = error.localizedDescription }
            login = SMAppService.mainApp.status == .enabled
          }
          Divider()
          Text("Local history").font(.headline)
          Text(
            "Keeps seven days of task labels, paths, process details and thread IDs on this Mac. Prompts and responses are never recorded by AgentLineage."
          ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          Button("Show records in Finder") { NSWorkspace.shared.open(directory) }
          Divider()
          Text(
            "The count includes live headless Claude processes, even when idle. Unregistered jobs use their folder as a label. Ended means the exit code was unavailable."
          ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          Spacer()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
      } else {
        Picker("", selection: $history) {
          Text("Live  \(feed.live.count)").tag(false)
          Text("History  \(feed.history.count)").tag(true)
        }.labelsHidden().pickerStyle(.segmented).padding(.horizontal, 16).padding(.top, 15)
          .onChange(of: history) { _, _ in
            query = ""
            selected = nil
          }
        if (history ? feed.history : feed.live).count > 3 || !query.isEmpty {
          TextField("Search tasks, threads or process IDs", text: $query).textFieldStyle(
            .roundedBorder
          ).padding(.horizontal, 16).padding(.top, 10)
        }
        if rows.isEmpty {
          VStack(spacing: 10) {
            Image(systemName: !query.isEmpty ? "magnifyingglass" : history ? "clock" : "moon.zzz")
              .font(.system(size: 31, weight: .light)).foregroundStyle(.secondary)
            Text(
              !query.isEmpty
                ? "No matches" : history ? "No recent jobs" : "No headless jobs running"
            ).font(.headline)
            Text(
              !query.isEmpty
                ? "Try a different search."
                : history
                  ? "Finished jobs will appear here for seven days."
                  : "New Claude jobs appear here automatically."
            ).foregroundStyle(.secondary).font(.callout)
            if !history && query.isEmpty, let last = feed.history.first {
              Button("View latest · " + last.label) { history = true }.buttonStyle(.link).lineLimit(
                1
              ).padding(.top, 6)
            }
          }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView {
            LazyVStack(spacing: 8) {
              ForEach(groups, id: \.self) { key in
                heading(key)
                ForEach(rows.filter { ($0.thread ?? "") == key }) { row in
                  Job(run: row, now: feed.now.timeIntervalSince1970, selected: $selected)
                }
              }
            }.padding(.horizontal, 16).padding(.vertical, 10)
          }
        }
      }
      if !feed.warning.isEmpty || !message.isEmpty {
        Text(feed.warning.isEmpty ? message : feed.warning).font(.caption).foregroundStyle(.orange)
          .padding(8).onTapGesture { message = "" }
      }
      Divider()
      HStack {
        Circle().fill(feed.warning.isEmpty ? green : .orange).frame(width: 6, height: 6)
        Text("Local  ·  " + feed.now.formatted(date: .omitted, time: .standard)).monospacedDigit()
        Spacer()
        Button("Quit AgentLineage") { NSApp.terminate(nil) }.buttonStyle(.plain)
      }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 12)
    }.frame(width: 420, height: panelHeight)
  }
}
