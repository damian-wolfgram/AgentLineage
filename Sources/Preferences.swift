import AppKit
import ServiceManagement
import SwiftUI

@MainActor final class PreferencesWindow {
  static let shared = PreferencesWindow()
  private var window: NSWindow?
  func show(_ feed: Feed) {
    if window == nil {
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 710, height: 514),
        styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered,
        defer: false)
      w.title = "AgentLineage Settings"
      w.isReleasedWhenClosed = false
      let host = NSHostingView(rootView: Preferences(feed: feed))
      host.sizingOptions = []
      host.frame = w.contentLayoutRect
      w.contentView = host
      w.minSize = NSSize(width: 640, height: 430)
      w.center()
      window = w
    }
    NSApp.activate()
    window?.makeKeyAndOrderFront(nil)
  }
}
enum PreferenceSection: String, CaseIterable {
  case general = "General"
  case alerts = "Notifications"
  case sharing = "Sharing"
  case usage = "Usage"
  case integrations = "Integrations"
  case updates = "Updates"
  var icon: String {
    switch self {
    case .general: return "gearshape"
    case .alerts: return "bell"
    case .sharing: return "laptopcomputer.and.arrow.down"
    case .usage: return "chart.bar"
    case .integrations: return "point.3.connected.trianglepath.dotted"
    case .updates: return "arrow.triangle.2.circlepath"
    }
  }
}
struct Preferences: View {
  @ObservedObject var feed: Feed
  @LocalState var section: PreferenceSection = .general
  @LocalState private var login = SMAppService.mainApp.status == .enabled
  @LocalState private var message = ""
  var body: some View {
    HStack(spacing: 0) {
      VStack(spacing: 4) {
        ForEach(PreferenceSection.allCases, id: \.self) { item in
          Button {
            section = item
          } label: {
            HStack(spacing: 9) {
              Image(systemName: item.icon).frame(width: 18).foregroundStyle(
                section == item ? Color.white : Color.accentColor)
              Text(item.rawValue)
              Spacer()
            }.padding(.horizontal, 10).frame(height: 34)
              .foregroundStyle(section == item ? Color.white : Color.primary)
              .background(
                section == item ? Color.blue : Color.clear, in: RoundedRectangle(cornerRadius: 8)
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(section == item ? .isSelected : [])
        }
        Spacer()
        Text("AgentLineage v" + UpdateKit.version).font(.callout).foregroundStyle(.secondary)
      }.padding(12).frame(width: 178).background(Color.secondary.opacity(0.07))
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text(section.rawValue).font(.title2.bold()).padding(.horizontal, 24).padding(.top, 20)
        Form {
          content
          if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }.formStyle(.grouped).toggleStyle(.switch).id(section)
      }
    }.onChange(of: section) { _, _ in message = "" }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
        _ in
        login = SMAppService.mainApp.status == .enabled
      }
  }
  @ViewBuilder private var content: some View {
    switch section {
    case .general:
      Section {
        Toggle(
          "Open at login",
          isOn: Binding(
            get: { login },
            set: { value in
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
            }))
        Toggle("Show CPU and memory in menu bar", isOn: $feed.showHealth)

      }
      Section {
        Text("Local history").font(.headline)
        Text(
          "Keeps seven days of task labels, paths, process details and thread IDs on this Mac. Prompts and responses are never recorded by AgentLineage."
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button("Show records in Finder") { NSWorkspace.shared.open(directory) }
        DisclosureGroup("How activity is tracked") {
          Text(
            "Counts live Claude, Codex and Antigravity jobs and observed subagents. Unregistered jobs use folder labels. Native Antigravity activity is estimated. Ended means the exit code was unavailable."
          ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }

      }
    case .alerts:
      Section { AlertView(feed: feed) }
      Section { QuotaControls(feed: feed) }
    case .sharing:
      if feed.pair != nil {
        Section {
          Toggle(
            "Share with paired Macs over Tailscale",
            isOn: Binding(get: { !feed.paused }, set: feed.setPaused))
          DisclosureGroup("What paired Macs can see") {
            Text(
              "Shares the Mac name, system load, temperatures, memory, uptime, task labels, project names, session IDs, usage summaries, app versions and update timing. Each Mac checks alerts independently."
            ).foregroundStyle(.secondary).font(.callout).fixedSize(
              horizontal: false, vertical: true)
          }
          Toggle("Share top app names and resource usage", isOn: $feed.shareResourceApps)
          Text(
            "Sends up to five names per category to paired Macs. No command arguments or file paths."
          ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

          if !feed.syncError.isEmpty { Text(feed.syncError).foregroundStyle(.orange) }
        }
      } else {
        Text("No paired Macs. Set up pairing over Tailscale to share activity.")
      }
    case .usage:
      Section {
        if feed.ownsClaude {
          Toggle("Read Claude Desktop limits automatically", isOn: $feed.desktopRefresh)
          Text("Requires Accessibility. Keep Claude Desktop open on the same account. Every five minutes, AgentLineage reads the Usage dashboard or briefly opens it while Claude is in the background.").font(.caption).foregroundStyle(.secondary)
          if feed.desktopRefresh {
            Button("Check Desktop now") {
              feed.lastDesktopCheck = 0
              feed.refreshUsage()
            }.disabled(feed.reading)
          }
        }
        Toggle("Automatically refresh Claude quota", isOn: $feed.autoClaude)
          .disabled(feed.desktopRefresh)
        Text(feed.claudeStatus).font(.callout).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
        if feed.ownsClaude, let versions = feed.checks.history, !versions.isEmpty {
          DisclosureGroup("Claude Code compatibility") {
            ForEach(versions.keys.sorted(by: >), id: \.self) { v in
              HStack {
                Text(v).monospacedDigit()
                Spacer()
                let state = versions[v]
                Text(
                  state == .verified
                    ? "Verified" : state == .unavailable ? "Unavailable" : state == .unsafe ? "Cache only" : "Incompatible"
                )
                .foregroundStyle(state == .verified ? green : Color.orange)
              }.font(.callout).padding(.top, 5)
            }
          }
        }

      }
    case .updates:
      Section { UpdateControls() }
    case .integrations:
      Section {
        Text("Claude subagents").font(.headline)
        Text(
          "Optional hooks show individual Claude subagents. Merge the example into your Claude settings to enable them."
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button("Copy hook configuration") {
          if let url = Bundle.main.url(forResource: "claude-hooks", withExtension: "json"),
            let config = try? String(contentsOf: url, encoding: .utf8)
          {
            copyValue(config)
            message = "Copied. Merge the hooks into ~/.claude/settings.json."
          }
        }

      }
    }
  }
}
