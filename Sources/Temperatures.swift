import Foundation
import IOKit

// Read only the floating-point temperature keys on supported Apple silicon models.
final class Temperatures {
  private var port: io_connect_t = 0
  private var cpu = [String]()
  private var gpu = [String]()
  init() {
    var name = [CChar](repeating: 0, count: 128)
    var length = name.count
    guard sysctlbyname("machdep.cpu.brand_string", &name, &length, nil, 0) == 0 else { return }
    let family = String(cString: name).split(separator: " ").dropFirst().first
    let keys: (String, String)
    switch family {
    case "M1": keys = ("Tp09 Tp0T Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b", "Tg05 Tg0D Tg0L Tg0T")
    case "M2": keys = ("Tp1h Tp1t Tp1p Tp1l Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j", "Tg0f Tg0j")
    case "M3":
      keys = (
        "Te05 Te0L Te0P Te0S Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E",
        "Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A"
      )
    case "M4":
      keys = (
        "Te05 Te0S Te09 Te0H Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e",
        "Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k"
      )
    case "M5":
      keys = (
        "Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y",
        "Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g"
      )
    case "M6":
      keys = (
        "Tp0j Tp0g Tp09 Tp07 Tp0m Tp0L Tp0I Tp0d Tp0E Tp0G Tp0b Tp05 Te07 Te08 Te09 Te0c Te0h Te0i",
        "Tg1e Tg0d Tg0c Tg0b Tg1c Tg1d Tg07 Tg1f Tg09 Tg0a Tg1g Tg1h"
      )
    default: return
    }
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
    guard service != 0 else { return }
    defer { IOObjectRelease(service) }
    guard IOServiceOpen(service, mach_task_self_, 0, &port) == KERN_SUCCESS else { return }
    func validKeys(_ list: String) -> [String] {
      list.split(separator: " ").map(String.init).filter { key in
        guard let bytes = read(key, info: true) else { return false }
        return bytes[28] == 4 && bytes[32...35].elementsEqual(" tlf".utf8)
      }
    }
    cpu = validKeys(keys.0)
    gpu = validKeys(keys.1)
  }
  deinit { if port != 0 { IOServiceClose(port) } }
  private func read(_ key: String, info: Bool) -> [UInt8]? {
    var input = [UInt8](repeating: 0, count: 80)
    input.replaceSubrange(0..<4, with: key.utf8.reversed())
    input[42] = info ? 9 : 5
    if !info { input[28] = 4 }
    var output = [UInt8](repeating: 0, count: 80)
    var size = output.count
    guard IOConnectCallStructMethod(port, 2, &input, 80, &output, &size) == KERN_SUCCESS,
      size == 80, output[40] == 0
    else { return nil }
    return output
  }
  func sample() -> (Int?, Int?) {
    func mean(_ keys: [String]) -> Int? {
      let numbers = keys.compactMap { key -> Float? in
        guard let data = read(key, info: false) else { return nil }
        let value = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 48, as: Float.self) }
        return (1...125).contains(value) ? value : nil
      }
      return numbers.isEmpty ? nil : Int((numbers.reduce(0, +) / Float(numbers.count)).rounded())
    }
    return (mean(cpu), mean(gpu))
  }
}
