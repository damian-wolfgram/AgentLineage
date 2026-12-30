import Darwin
import Foundation
import SystemConfiguration

enum ComputerName {
  static func current() -> String? {
    clean(SCDynamicStoreCopyComputerName(nil, nil) as String?)
  }

  static func clean(_ raw: String?) -> String? {
    guard let raw, raw.utf8.count <= 1024 else { return nil }
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty,
      value.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    else { return nil }
    return String(value.prefix(48))
  }
}

struct Device: Equatable, Codable, Identifiable {
  let id, name, ip: String
  var alias: String?
  var followComputerName: Bool?

  // Display copies only. Never alter the pairing used for routing or equality checks.
  func displaying(_ raw: String?) -> Device {
    guard followComputerName != false, let label = ComputerName.clean(raw) else { return self }
    return Device(id: id, name: label, ip: ip, alias: alias, followComputerName: followComputerName)
  }

  var validDevice: Bool {
    let parts = ip.components(separatedBy: ".").compactMap { UInt8($0) }
    return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
      && parts.map(String.init).joined(separator: ".") == ip
      && [id, alias ?? "passive"].allSatisfy {
        $0.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9_-]{0,62}\z"#, options: .regularExpression) != nil
      }
      && !name.isEmpty && name.count <= 48
  }
}
struct Pairing: Equatable, Codable {
  let local: Device
  let peers: [Device]
  static let folder = directory.deletingLastPathComponent().appendingPathComponent("Fleet")
  static let config = folder.appendingPathComponent("pairing.json")
  static let pause = folder.appendingPathComponent("paused")
  static func load() -> Pairing? {
    guard let data = try? Data(contentsOf: config),
      let pair = try? JSONDecoder().decode(Self.self, from: data)
    else { return nil }
    let all = pair.peers + [pair.local]
    guard all.allSatisfy({ $0.validDevice }), Set(all.map { $0.id }).count == all.count,
      Set(all.map { $0.ip }).count == all.count
    else { return nil }
    return pair
  }
  var enabled: Bool {
    !fm.fileExists(atPath: Self.pause.path) && Pairing.load() == self
  }
  func accepts(_ peer: Device, connection: String) -> Bool {
    let fields = connection.split(separator: " ")
    return fields.count == 4 && fields[0] == peer.ip && fields[2] == local.ip && peer.alias == nil
  }
}

// An allowlist separate from the on-disk Run format. Titles resolve only in the viewer's index.
struct SharedJob: Codable {
  let id: String, pid: Int32, start: Double, end: Double?, code: Int32?, provider: Provider
  let label: String, project: String, thread: String?, origin: String?, state: String
  let tracked: Bool, child: Bool, parent: String?
  init(_ r: Run) {
    id = r.id
    pid = r.pid
    start = r.start
    end = r.end
    code = r.code
    provider = r.engine
    project = String((r.projectKey as NSString).lastPathComponent.prefix(80))
    label =
      r.tracked && r.childID == nil
      ? String(r.label.prefix(120))
      : (r.childID != nil
        ? provider.rawValue + " subagent"
        : (project.isEmpty ? provider.rawValue + " CLI" : project))
    thread = valid(r.thread)
    let parts = (r.origin ?? "").components(separatedBy: ":")
    if parts.count == 2, let sid = valid(parts[1]), Provider(rawValue: parts[0]) != nil {
      origin = parts[0] + ":" + sid
    } else {
      origin = r.origin == "Terminal" ? "Terminal" : nil
    }
    state = r.state
    tracked = r.tracked
    child = r.childID != nil
    parent = r.parentID
  }
  func row(_ device: Device, labels: [String: String]) -> Run {
    var r = Run(
      id: device.id + ":" + id, pid: pid, birth: 0, start: start, thread: valid(thread),
      label: label, path: "", tracked: tracked, end: end, code: code, state: state)
    r.provider = provider
    r.origin = origin
    r.project = project
    r.childID = child ? id : nil
    r.parentID = parent
    r.parentLabel = parent.flatMap { labels[$0] }
    r.attribution =
      device.name + " · " + (child && provider == .agy ? "Estimated activity" : r.evidence)
    return r
  }
}
struct Snapshot: Codable {
  var computerName: String?
  var resources: Resources?
  var appUpdate: MacUpdate?
  var installIntent: Double?
  var claudeRequest: Double?
  var claudeCacheOnly: Bool?
  var usage: UsageReport?
  let version: Int, source: String, time: Double, cpu: Int?, pressure: String, samples: [Int],
    jobs: [SharedJob]
  init(
    _ device: Device, _ health: Health, _ rows: [Run],
    at now: Double = Date().timeIntervalSince1970, usage: UsageReport? = nil
  ) {
    self.usage = usage
    version = 1
    source = device.id
    time = now
    cpu = health.cpu
    pressure = health.pressure.rawValue
    samples = health.samples
    jobs = (rows.filter { $0.live } + rows.filter { !$0.live }.prefix(200)).map(SharedJob.init)
  }
  var health: Health {
    Health(cpu: cpu, pressure: Pressure(rawValue: pressure) ?? .unknown, samples: samples)
  }
  func fresh(_ now: Double) -> Bool { (-5...16).contains(now - time) }
  func rows(_ device: Device, at now: Double) -> [Run] {
    let display = device.displaying(computerName)
    let labels = Dictionary(jobs.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })
    return jobs.filter { $0.end.map { now - $0 <= 604800 } ?? fresh(now) }.map {
      $0.row(display, labels: labels)
    }
  }
  static func url(_ device: Device) -> URL {
    Pairing.folder.appendingPathComponent("snapshot-" + device.id + ".json")
  }
  static func decode(_ data: Data, _ device: Device) -> Snapshot? {
    guard data.count <= 1_048_576, let s = try? JSONDecoder().decode(Self.self, from: data),
      (0...1e11).contains(s.time), s.source == device.id, s.version == 1,
      s.usage?.validReport != false, s.appUpdate?.valid != false, s.resources?.valid != false,
      s.samples.count <= 20, (s.samples + [s.cpu ?? 0]).allSatisfy({ (0...100).contains($0) }),
      s.jobs.count <= 1500, Set(s.jobs.map { $0.id }).count == s.jobs.count,
      s.jobs.allSatisfy({
        (0...1e11).contains($0.start) && (0...1e11).contains($0.end ?? 0) && $0.label.count <= 120
          && $0.id.count <= 128
      })
    else { return nil }
    return s
  }
  static func read(_ d: Device) -> Snapshot? {
    guard let data = try? Data(contentsOf: url(d)) else { return nil }
    return decode(data, d)
  }
  func save(_ d: Device) throws {
    let data = try JSONEncoder().encode(self)
    guard data.count <= 1_048_576 else { throw LinkError.invalid }
    try data.write(to: Self.url(d), options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.url(d).path)
  }
}

enum LinkError: Error { case invalid }
// One request at a time. Limit frame size and wait time even when a peer sleeps mid-frame.
struct Channel {
  let input, output: Int32
  func transfer(_ bytes: inout Data, writing: Bool) throws {
    let fd = writing ? output : input
    var p = pollfd(fd: fd, events: Int16(writing ? POLLOUT : POLLIN), revents: 0)
    let deadline = ProcessInfo.processInfo.systemUptime + 12
    try bytes.withUnsafeMutableBytes { (buf: UnsafeMutableRawBufferPointer) in
      var offset = 0
      while offset < buf.count {
        let timeout = Int32(1000 * (deadline - ProcessInfo.processInfo.systemUptime))
        guard timeout > 0, poll(&p, 1, timeout) > 0 else { throw LinkError.invalid }
        let ptr = buf.baseAddress!.advanced(by: offset)
        let n =
          writing
          ? Darwin.write(fd, ptr, min(512, buf.count - offset))
          : Darwin.read(fd, ptr, buf.count - offset)
        guard n > 0 else { throw LinkError.invalid }
        offset += n
      }
    }
  }
  func send(_ device: Device) throws {
    guard let s = Snapshot.read(device), s.fresh(Date().timeIntervalSince1970) else {
      throw LinkError.invalid
    }
    var body = try JSONEncoder().encode(s)
    var header = Data(String(format: "%08d", body.count).utf8)
    try transfer(&header, writing: true)
    try transfer(&body, writing: true)
  }
  func receive(_ device: Device, _ pairing: Pairing) throws {
    var header = Data(count: 8)
    try transfer(&header, writing: false)
    guard let size = Int(String(decoding: header, as: UTF8.self)), (1...1_048_576).contains(size)
    else { throw LinkError.invalid }
    var body = Data(count: size)
    try transfer(&body, writing: false)
    guard pairing.enabled, let s = Snapshot.decode(body, device),
      s.fresh(Date().timeIntervalSince1970)
    else { throw LinkError.invalid }
    try s.save(device)
  }
}
struct SSHBackoff {
  private var delay = 5
  mutating func next(connected: Bool) -> Int {
    if connected { delay = 5 }
    let result = delay
    delay = min(300, delay * 2)
    return result
  }
}

extension Pairing {
  func respond(_ id: String) throws {
    guard let peer = peers.first(where: { $0.id == id }),
      accepts(peer, connection: env["SSH_CONNECTION"] ?? "")
    else { throw LinkError.invalid }
    let io = Channel(input: STDIN_FILENO, output: STDOUT_FILENO)
    while enabled {
      try io.receive(peer, self)
      try io.send(local)
    }
  }
  func connect(_ peer: Device, _ alias: String, connected: inout Bool) throws {
    let task = Process()
    let request = Pipe()
    let reply = Pipe()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    task.arguments = [
      "-T", "-oBatchMode=yes", "-oStrictHostKeyChecking=yes", "-oConnectTimeout=7",
      "-oForwardAgent=no", "-oForwardX11=no", "-oClearAllForwardings=yes", "-oControlPath=none",
      "-oServerAliveInterval=6", "-oServerAliveCountMax=2", "-oHostName=" + peer.ip,
      "-oBindAddress=" + local.ip, alias,
      "~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --exchange " + local.id,
    ]
    task.standardInput = request
    task.standardOutput = reply
    task.standardError = FileHandle.nullDevice
    try task.run()
    defer {
      try? request.fileHandleForWriting.close()
      if task.isRunning { task.terminate() }
      task.waitUntilExit()
    }
    let io = Channel(
      input: reply.fileHandleForReading.fileDescriptor,
      output: request.fileHandleForWriting.fileDescriptor)
    while enabled && task.isRunning {
      try io.send(local)
      try io.receive(peer, self)
      connected = true
      Thread.sleep(forTimeInterval: 5)
    }
  }
  func start() {
    for peer in peers {
      guard let alias = peer.alias else { continue }
      DispatchQueue(label: "fleet." + peer.id, qos: .utility).async {
        var retry = SSHBackoff()
        while true {
          guard enabled, Snapshot.read(local)?.fresh(Date().timeIntervalSince1970) == true else {
            retry = SSHBackoff()
            Thread.sleep(forTimeInterval: 5)
            continue
          }
          var connected = false
          try? connect(peer, alias, connected: &connected)
          let wait = retry.next(connected: connected)
          for _ in 0..<(wait / 5) {
            Thread.sleep(forTimeInterval: 5)
            if !enabled { break }
          }
        }
      }
    }
  }
}

struct AlertPolicy: Codable, Equatable {
  var cpu = false, memory = false, offline = false, threshold = 90, seconds = 60
}
struct AlertState {
  var since: Double?, last: Double?, lost: Double?
  var high = false, critical = false, disconnected = false
  mutating func check(_ health: Health?, _ rule: AlertPolicy, _ time: Double) -> [String] {
    var events = [String]()
    if let last, time - last > 16 || time < last { since = nil }
    last = time
    guard let health else {
      since = nil
      lost = lost ?? time
      if rule.offline && !disconnected && time - (lost ?? time) >= 30 {
        events.append("Connection lost")
        disconnected = true
      }
      return events
    }
    if rule.offline && disconnected { events.append("Back online") }
    lost = nil
    disconnected = false
    if let value = health.cpu, value >= rule.threshold {
      since = since ?? time
      if rule.cpu && !high && time - (since ?? time) >= Double(rule.seconds) {
        events.append("CPU at or above \(rule.threshold)% for \(rule.seconds)s")
        high = true
      }
    } else {
      since = nil
      if let value = health.cpu, value <= rule.threshold - 5 { high = false }
    }
    if rule.memory && health.pressure == .critical && !critical {
      events.append("Critical memory pressure")
      critical = true
    }
    if health.pressure == .normal || health.pressure == .warning { critical = false }
    return events
  }
}
