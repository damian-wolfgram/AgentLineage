import Darwin
import SwiftUI
import UserNotifications

// The old menu process stays alive until the new menu has run its own event loop.
// No launcher, provider, SSH session or agent PID is ever sent a signal.
final class Updates: ObservableObject {
  static let shared = Updates()
  private let defaults = UserDefaults.standard
  @Published var checks = UserDefaults.standard.bool(forKey: "checkReleases") {
    didSet {
      defaults.set(checks, forKey: "checkReleases")
      if !checks { automatic = false }
    }
  }
  @Published var automatic = UserDefaults.standard.bool(forKey: "installReleases") {
    didSet { defaults.set(automatic, forKey: "installReleases") }
  }
  @Published var status = UserDefaults.standard.string(forKey: "releaseStatus") ?? ""
  @Published var last = UserDefaults.standard.double(forKey: "lastReleaseCheck")
  @Published var busy = false
  @Published var available: Release?
  var offer: Release? { blocked ? nil : available }
  @Published var notify = UserDefaults.standard.bool(forKey: "releaseNotifications") {
    didSet {
      defaults.set(notify, forKey: "releaseNotifications")
      if notify {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { allowed, _ in
          DispatchQueue.main.async {
            self.permissionHint = allowed ? "" : "Allow notifications in System Settings."
            if allowed { self.announce() }
          }
        }
      } else {
        permissionHint = ""
      }
    }
  }
  @Published var permissionHint = ""
  func announce() {
    guard let release = offer,
      UpdatePolicy.announce(
        build: release.build, notified: defaults.integer(forKey: "notifiedRelease"),
        enabled: notify, blocked: blocked)
    else { return }
    let content = UNMutableNotificationContent()
    content.title = "AgentLineage v" + release.version + " available"
    content.body =
      automatic
      ? "Automatic installation is enabled on this Mac."
      : "Open AgentLineage to install the update."
    let request = UNNotificationRequest(
      identifier: "release-\(release.build)", content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request) { error in
      DispatchQueue.main.async {
        if error == nil {
          self.defaults.set(release.build, forKey: "notifiedRelease")
        } else {
          self.permissionHint = "Check notification permissions in System Settings."
        }
      }
    }
  }
  func installNow() {
    guard offer != nil, !busy else { return }
    manual = true
    status = "Install pending…"
  }
  var switching = false
  @Published var manual = false
  private var firstTick = true
  var intent: Double?
  private var lock: Int32 = -1
  var now: Double { Date().timeIntervalSince1970 }
  var blocked: Bool {
    available.map { $0.build == defaults.integer(forKey: "failedBuild") } ?? false
  }
  func report(_ message: String) {
    status = message
    defaults.set(message, forKey: "releaseStatus")
    #if UPDATE_LAB
      try? Data(message.utf8).write(
        to: UpdateKit.root.appendingPathComponent("status"), options: .atomic)
    #endif
  }
  func check() {
    guard !busy, !manual else { return }
    busy = true
    available = nil
    intent = nil
    manual = false
    status = "Checking GitHub…"
    defaults.set(now, forKey: "releaseAttempt")
    DispatchQueue.global(qos: .utility).async {
      let result = Result { try UpdateKit.latest() }
      DispatchQueue.main.async {
        self.busy = false
        switch result {
        case .failure(let error):
          self.defaults.set(true, forKey: "releaseRetry")
          self.report((error as? UpdateError ?? .network).rawValue)
        case .success(let release):
          self.last = self.now
          self.defaults.set(self.last, forKey: "lastReleaseCheck")
          self.defaults.set(false, forKey: "releaseRetry")
          self.defaults.set(release?.build ?? 0, forKey: "pendingBuild")
          self.available = release
          if let r = release {
            self.announce()
            if self.defaults.integer(forKey: "seenBuild") != r.build {
              self.defaults.set(r.build, forKey: "seenBuild")
              self.defaults.set(self.now, forKey: "seenAt")
            }
            self.report(
              self.blocked
                ? "Rolled back · v" + r.version + " blocked" : "v" + r.version + " available")
          } else {
            self.report("Up to date")
          }
        }
      }
    }
  }
  func tick(_ feed: Feed) {
    guard !busy else { return }
    let t = now
    let resume = firstTick && defaults.integer(forKey: "pendingBuild") > UpdateKit.build
    firstTick = false
    if checks && !manual
      && (resume
        || Release.due(
          t, last: defaults.double(forKey: "releaseAttempt"),
          failed: defaults.bool(forKey: "releaseRetry")))
    {
      check()
      return
    }
    guard let r = available, !blocked, manual || (checks && automatic) else {
      intent = nil
      return
    }
    #if !UPDATE_LAB
      if !manual {
        let wait = Release.delay(
          receiver: !feed.ownsClaude, first: defaults.double(forKey: "seenAt"), now: t)
        if wait > 0 {
          status =
            "v" + r.version + " · Paired Mac delay · " + String(Int(ceil(wait / 60))) + " min"
          return
        }
        if let pair = feed.pair, pair.enabled {
          // Advertise intent for two exchange cycles. Lower ID wins simultaneous starts.
          for peer in pair.peers {
            if let s = Snapshot.read(peer), s.fresh(t), let since = s.installIntent,
              (0...180).contains(t - since), intent == nil || peer.id < pair.local.id
            {
              intent = nil
              status = "Waiting for paired Mac to finish"
              return
            }
          }
          if intent == nil { intent = t }
          if t - (intent ?? t) < 12 {
            status = "Coordinating with paired Mac…"
            return
          }
        }
      }
    #endif
    guard !feed.reading else {
      status = "Waiting for quota check…"
      return
    }
    install(r, feed: feed, userInitiated: manual)
    manual = false
  }
  func releaseLock() {
    if lock >= 0 {
      close(lock)
      lock = -1
    }
    intent = nil
    busy = false
    switching = false
  }
  func install(_ release: Release, feed: Feed, userInitiated: Bool) {
    let root = UpdateKit.root
    let token = UUID().uuidString
    let dir = root.appendingPathComponent(token)
    lock = open(
      root.appendingPathComponent("install.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
      releaseLock()
      return
    }
    busy = true
    status = "Downloading and verifying v" + release.version + "…"
    DispatchQueue.global(qos: .utility).async {
      do {
        try UpdateKit.prepare(release, dir: dir)
        DispatchQueue.main.async {
          if feed.reading {
            try? fm.removeItem(at: dir)
            self.releaseLock()
            self.manual = userInitiated
            return
          }
          self.switching = true
          self.status = "Validating startup…"
          self.swap(release, dir: dir, token: token)
        }
      } catch {
        try? fm.removeItem(at: dir)
        DispatchQueue.main.async {
          self.available = nil
          self.releaseLock()
          self.defaults.set(true, forKey: "releaseRetry")
          self.report((error as? UpdateError ?? .disk).rawValue)
        }
      }
    }
  }
  func swap(_ release: Release, dir: URL, token: String) {
    let backup = dir.appendingPathComponent("AgentLineage.app")
    DispatchQueue.global(qos: .userInitiated).async {
      var exchanged = false
      do {
        try UpdateKit.exchange(backup)
        exchanged = true
        try UpdateKit.run(
          "/usr/bin/open", ["-n", "-g", UpdateKit.app.path, "--args", "--update-trial", token])
        let file = dir.appendingPathComponent("ready")
        var ok = false
        for _ in 0..<100 {
          Thread.sleep(forTimeInterval: 0.2)
          if let s = try? String(contentsOf: file, encoding: .utf8),
            s.hasPrefix(String(release.build) + ":"),
            let pid = Int32(s.dropFirst(String(release.build).count + 1)), pid > 1,
            pid != getpid(),
            let birth = processStart(pid), birth > Date().timeIntervalSince1970 - 30
          {
            Thread.sleep(forTimeInterval: 1)
            ok = processStart(pid) == birth
            break
          }
        }
        guard ok else { throw UpdateError.launch }
        try Data(release.version.utf8).write(
          to: dir.appendingPathComponent("commit"), options: .atomic)
        DispatchQueue.main.async {
          self.defaults.removeObject(forKey: "pendingBuild")
          self.report("Installed v" + release.version)
          self.defaults.synchronize()
          self.switching = false
          NSApp.terminate(nil)
        }
      } catch {
        var failure: UpdateError = exchanged ? .launch : .disk
        if exchanged {
          do { try UpdateKit.exchange(backup) } catch { failure = .restore }
        }
        let reason = failure
        if reason != .restore { try? fm.removeItem(at: dir) }
        DispatchQueue.main.async {
          self.defaults.set(release.build, forKey: "failedBuild")
          self.releaseLock()
          self.report(reason.rawValue)
        }
      }
    }
  }
  // Only a replacement launched by the old menu instance participates.
  static func trial(_ start: @escaping () -> Void) {
    let args = CommandLine.arguments
    guard args.count == 3, args[1] == "--update-trial", UUID(uuidString: args[2]) != nil else {
      start()
      return
    }
    let dir = UpdateKit.root.appendingPathComponent(args[2])
    #if UPDATE_LAB
      if fm.fileExists(atPath: UpdateKit.root.appendingPathComponent("fail-start").path) {
        exit(73)
      }
    #endif
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
      DispatchQueue.global().async {
        do {
          try UpdateKit.check(UpdateKit.app, version: UpdateKit.version, build: UpdateKit.build)
          #if !UPDATE_LAB
            _ = try scan()
          #endif
          try Data((String(UpdateKit.build) + ":" + String(getpid())).utf8).write(
            to: dir.appendingPathComponent("ready"), options: .atomic)
          for _ in 0..<125 {
            if let value = try? String(
              contentsOf: dir.appendingPathComponent("commit"), encoding: .utf8),
              value == UpdateKit.version
            {
              DispatchQueue.main.async { start() }
              return
            }
            if !fm.fileExists(atPath: dir.path) { break }
            Thread.sleep(forTimeInterval: 0.2)
          }
        } catch {}
        exit(74)
      }
    }
  }
}
struct UpdateControls: View {
  @ObservedObject var updater = Updates.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Updates").font(.headline)
        Spacer()
        Text("v" + UpdateKit.version).foregroundStyle(.secondary)
      }
      Toggle("Automatically check for updates", isOn: $updater.checks)
      Toggle("Automatically install updates", isOn: $updater.automatic).disabled(!updater.checks)
      Toggle("Notify me when an update is available", isOn: $updater.notify)
      if !updater.permissionHint.isEmpty { Text(updater.permissionHint).font(.caption) }
      Text("Checks GitHub every six hours. Only the menu app restarts.").font(.caption)
        .foregroundStyle(.secondary)
      HStack {
        Button("Check for Updates Now") { updater.check() }
        if let r = updater.available, !updater.blocked {
          Button("Install v" + r.version) { updater.installNow() }.disabled(updater.manual)
        }
      }
      if !updater.status.isEmpty { Text(updater.status).font(.callout) }
      Text(
        updater.last > 0
          ? "Last checked "
            + Date(timeIntervalSince1970: updater.last).formatted(
              date: .abbreviated, time: .shortened) : "Last checked · Never"
      ).font(.caption).foregroundStyle(.secondary)
    }.disabled(updater.busy)
  }
}

extension Updates {
  func summary(receiver: Bool) -> MacUpdate {
    MacUpdate.summary(
      version: UpdateKit.version, now: now, last: last,
      attempt: defaults.double(forKey: "releaseAttempt"), checks: checks, automatic: automatic,
      retry: defaults.bool(forKey: "releaseRetry"), target: available?.version, blocked: blocked,
      busy: busy, manual: manual, receiver: receiver, seen: defaults.double(forKey: "seenAt"))
  }
}
