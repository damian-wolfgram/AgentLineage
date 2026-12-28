import Darwin
import Foundation

enum Pressure: String {
  case normal = "Normal"
  case warning = "Warning"
  case critical = "Critical"
  case unknown = "Unavailable"
  init(level: Int32) {
    switch level {
    case 1: self = .normal
    case 2: self = .warning
    case 4: self = .critical
    default: self = .unknown
    }
  }
  static func read() -> Pressure {
    var value: Int32 = 0
    var size = MemoryLayout.size(ofValue: value)
    guard sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &size, nil, 0) == 0,
      size == MemoryLayout<Int32>.size
    else { return .unknown }
    return Pressure(level: value)
  }
  var symbol: String {
    switch self {
    case .normal: return "checkmark.circle"
    case .warning: return "exclamationmark.triangle.fill"
    case .critical: return "exclamationmark.octagon.fill"
    case .unknown: return "questionmark.circle"
    }
  }
}
struct Ticks {
  let user, system, idle, nice: UInt32
  static func read() -> Ticks? {
    var counters = host_cpu_load_info()
    var count = mach_msg_type_number_t(
      MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let result = withUnsafeMutablePointer(to: &counters) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard result == KERN_SUCCESS, Int(count) == capacity else { return nil }
    let t = counters.cpu_ticks
    return Ticks(user: t.0, system: t.1, idle: t.2, nice: t.3)
  }
  func percent(since old: Ticks) -> Int? {
    // Mach exposes wrapping 32-bit counters aggregated across all logical cores.
    let busy = UInt64(user &- old.user) + UInt64(system &- old.system) + UInt64(nice &- old.nice)
    let total = busy + UInt64(idle &- old.idle)
    guard total > 0 else { return nil }
    return Int((100 * Double(busy) / Double(total)).rounded())
  }
}
struct Health {
  var cpu: Int?
  var pressure: Pressure = .unknown
  var samples: [Int] = []
  var percent: String { cpu.map { String($0) + "%" } ?? "—" }
  var summary: String { "CPU " + percent + " · Memory pressure " + pressure.rawValue }
}
struct HealthSampler {
  private var previous: Ticks?
  private var last: Date?
  private var health = Health()
  mutating func sample(
    at date: Date = Date(), ticks: Ticks? = Ticks.read(), pressure: Pressure = .read()
  ) -> Health {
    let interval = date.timeIntervalSince(last ?? date)
    if interval > 7 || interval < 0 {
      previous = nil
      health.samples = []
    }
    health.cpu = previous.flatMap { base in ticks?.percent(since: base) }
    health.pressure = pressure
    if let value = health.cpu {
      health.samples = Array((health.samples + [value]).suffix(20))
    } else {
      health.samples = []
    }
    previous = ticks
    last = date
    return health
  }
}
