import Darwin
import Foundation
import IOKit

struct MemoryReadout: Codable {
  let total, used, compressed, cached, wired: Int  // MiB
  let swap: Int?
  static func read() -> Self? {
    var stats = vm_statistics64()
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let n = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(n)
    let result = withUnsafeMutablePointer(to: &stats) { p in
      p.withMemoryRebound(to: integer_t.self, capacity: n) {
        host_statistics64(host, HOST_VM_INFO64, $0, &count)
      }
    }
    guard result == KERN_SUCCESS, Int(count) == n else { return nil }
    var vm = xsw_usage()
    var size = MemoryLayout.size(ofValue: vm)
    let ok = sysctlbyname("vm.swapusage", &vm, &size, nil, 0) == 0
    let total = Int(ProcessInfo.processInfo.physicalMemory >> 20)
    func mb(_ pages: UInt32) -> Int { (Int(pages) * Int(getpagesize())) >> 20 }
    let compressed = mb(stats.compressor_page_count)
    let wired = mb(stats.wire_count)
    let reclaimable = mb(stats.purgeable_count)
    let used = min(total, wired + compressed + max(0, mb(stats.internal_page_count) - reclaimable))
    return Self(
      total: total, used: used, compressed: compressed,
      cached: mb(stats.external_page_count) + reclaimable, wired: wired,
      swap: ok ? Int(vm.xsu_used >> 20) : nil)
  }
  var valid: Bool {
    (1...16_777_216).contains(total)
      && [used, compressed, cached, wired].allSatisfy { (0...total).contains($0) }
      && (0...16_777_216).contains(swap ?? 0)
  }
}

struct AppLoad: Codable, Identifiable {
  let name: String
  let value: Int  // tenths of a percent, or MiB
  var id: String { name }
  func fraction(memory: Bool, capacity: Int?) -> Double {
    let total = memory ? max(1, capacity ?? 0) : 1000
    return memory && capacity == nil ? 0 : min(1, Double(value) / Double(total))
  }
  static func safe(_ name: String) -> Bool {
    !name.isEmpty && name.utf8.count <= 128 && !name.contains("/")
      && name.rangeOfCharacter(from: .controlCharacters) == nil
  }
}
struct AppLeaders: Codable {
  let cpu, gpu, memory: [AppLoad]
  var valid: Bool {
    [cpu, gpu, memory].allSatisfy { items in
      items.count <= 5 && Set(items.map(\.name)).count == items.count
        && items.allSatisfy {
          AppLoad.safe($0.name) && (1...16_777_216).contains($0.value)
        }
    }
  }
}
struct Resources: Codable {
  let sampled: Double
  let cpuTemp, gpuTemp, gpu: Int?
  let memory: MemoryReadout?
  let uptime: Int
  let gpuHistory, ramHistory: [Int]
  var apps: AppLeaders?
  var valid: Bool {
    (0...1e11).contains(sampled) && (0...3_153_600_000).contains(uptime)
      && [cpuTemp, gpuTemp].compactMap { $0 }.allSatisfy { (1...125).contains($0) }
      && gpuHistory.count <= 20 && ramHistory.count <= 20
      && (gpuHistory + ramHistory + [gpu ?? 0]).allSatisfy { (0...100).contains($0) }
      && memory?.valid != false && apps?.valid != false
  }
  func fresh(_ time: Double) -> Bool { (-5...16).contains(time - sampled) }
  func shared(includeApps: Bool) -> Self {
    var copy = self
    if !includeApps { copy.apps = nil }
    return copy
  }
}

private struct GPUReading {
  var busy: Int?
  var clients = [UInt64: (pid: Int32, time: UInt64, name: String)]()
  init() {
    let accelerator = IOServiceGetMatchingService(
      kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
    guard accelerator != 0 else { return }
    defer { IOObjectRelease(accelerator) }
    func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
      IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue()
    }
    if let stats = property(accelerator, "PerformanceStatistics") as? [String: Any],
      let n = stats["Device Utilization %"] as? Int, (0...100).contains(n)
    {
      busy = n
    }
    var iter: io_iterator_t = 0
    guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &iter) == KERN_SUCCESS
    else { return }
    defer { IOObjectRelease(iter) }
    while true {
      let child = IOIteratorNext(iter)
      if child == 0 { break }
      defer { IOObjectRelease(child) }
      var id: UInt64 = 0
      guard IOObjectConformsTo(child, "AGXDeviceUserClient") != 0,
        let usage = property(child, "AppUsage") as? [[String: Any]], !usage.isEmpty,
        let who = property(child, "IOUserClientCreator") as? String, who.hasPrefix("pid "),
        let sep = who.firstIndex(of: ","), let pid = Int32(who[..<sep].dropFirst(4)),
        IORegistryEntryGetRegistryEntryID(child, &id) == KERN_SUCCESS
      else { continue }
      let time = usage.compactMap { ($0["accumulatedGPUTime"] as? NSNumber)?.uint64Value }.reduce(
        UInt64(0), &+)
      clients[id] = (pid, time, String(who[sep...].dropFirst(2)))
    }
  }
}

final class ResourceSampler {
  private lazy var sensors = Temperatures()
  private struct Counter {
    let start, cpu: UInt64
    let name: String
  }
  private var previous = [Int32: Counter]()
  private var previousGPU: GPUReading?
  private var last: UInt64?
  private var gpuHistory = [Int]()
  private var ramHistory = [Int]()
  static func appName(_ pid: Int32) -> String? {
    var path = [CChar](repeating: 0, count: 4096)
    if proc_pidpath(pid, &path, 4096) > 0 {
      let parts = String(cString: path).split(separator: "/")
      if let app = parts.first(where: { $0.hasSuffix(".app") }) {
        let name = String(app.dropLast(4))
        if AppLoad.safe(name) { return name }
      }
    }
    var buffer = [CChar](repeating: 0, count: 128)
    guard proc_name(pid, &buffer, 128) > 0 else { return nil }
    let name = String(cString: buffer)
    return AppLoad.safe(name) ? name : nil
  }
  static func top(_ values: [String: Double]) -> [AppLoad] {
    values.compactMap { name, value -> AppLoad? in
      guard AppLoad.safe(name), value.isFinite, value >= 0.5, value <= 16_777_216 else {
        return nil
      }
      return AppLoad(name: name, value: Int(value.rounded()))
    }.sorted { $0.value == $1.value ? $0.name < $1.name : $0.value > $1.value }.prefix(5).map { $0 }
  }
  func sample() -> Resources {
    let now = mach_absolute_time()
    let delta = Double(now &- (last ?? now))
    var base = mach_timebase_info_data_t()
    mach_timebase_info(&base)
    let ns = delta * Double(base.numer) / Double(base.denom)
    let reset = ns > 12e9 || ns < 1e8
    if reset {
      gpuHistory = []
      ramHistory = []
      previous = [:]
      previousGPU = nil
    }
    last = now
    let memory = MemoryReadout.read()
    let gpu = GPUReading()
    let temps = sensors.sample()
    if let value = gpu.busy {
      gpuHistory = Array((gpuHistory + [value]).suffix(20))
    } else {
      gpuHistory = []
    }
    if let m = memory {
      ramHistory = Array((ramHistory + [100 * m.used / max(1, m.total)]).suffix(20))
    } else {
      ramHistory = []
    }
    var current = [Int32: Counter]()
    var cpu = [String: Double]()
    var ram = [String: Double]()
    var graphics = [String: Double]()
    let cores = Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
    var pids = [Int32](repeating: 0, count: max(4096, Int(proc_listallpids(nil, 0)) + 256))
    let count = proc_listallpids(&pids, Int32(pids.count * 4))
    for pid in pids.prefix(max(0, Int(count))) where pid > 0 {
      var ru = rusage_info_v2()
      let ok = withUnsafeMutablePointer(to: &ru) { p in
        p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
          proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
        }
      }
      guard ok == 0 else { continue }
      let old = previous[pid].flatMap { $0.start == ru.ri_proc_start_abstime ? $0 : nil }
      guard let name = old?.name ?? Self.appName(pid) else { continue }
      let ticks = ru.ri_user_time &+ ru.ri_system_time
      if let old, ticks >= old.cpu {
        cpu[name, default: 0] += 1000 * Double(ticks - old.cpu) / delta / cores
      }
      ram[name, default: 0] += Double(ru.ri_phys_footprint) / 1_048_576
      current[pid] = Counter(start: ru.ri_proc_start_abstime, cpu: ticks, name: name)
    }
    for (id, client) in gpu.clients {
      guard let old = previousGPU?.clients[id], client.pid == old.pid, client.time >= old.time
      else { continue }
      let name = current[client.pid]?.name ?? client.name
      graphics[name, default: 0] += 1000 * Double(client.time - old.time) / ns
    }
    previous = current
    previousGPU = gpu
    let apps = AppLeaders(cpu: Self.top(cpu), gpu: Self.top(graphics), memory: Self.top(ram))
    var boot = timeval()
    var size = MemoryLayout.size(ofValue: boot)
    let seconds =
      sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0
      ? max(0, Int(Date().timeIntervalSince1970) - Int(boot.tv_sec))
      : Int(ProcessInfo.processInfo.systemUptime)
    return Resources(
      sampled: Date().timeIntervalSince1970, cpuTemp: temps.0, gpuTemp: temps.1, gpu: gpu.busy,
      memory: memory, uptime: seconds, gpuHistory: gpuHistory, ramHistory: ramHistory, apps: apps)
  }
}
