import SwiftUI

struct HealthView: View {
  let health: Health
  var gpu: Int? = nil
  var pressureColor: Color {
    switch health.pressure {
    case .normal: return green
    case .warning: return .orange
    case .critical: return .red
    case .unknown: return .secondary
    }
  }
  var body: some View {
    HStack(spacing: 18) {
      metric("CPU", health.percent)
      Divider().frame(height: 30)
      metric("GPU", gpu.map { "\($0)%" } ?? "—")
      Divider().frame(height: 30)
      VStack(alignment: .leading, spacing: 3) {
        Text("Memory pressure").font(.callout).foregroundStyle(.secondary)
        HStack(spacing: 6) {
          Image(systemName: health.pressure.symbol).foregroundStyle(pressureColor)
          Text(health.pressure.rawValue).font(.system(size: 16, weight: .semibold))
        }
      }.frame(width: 155, alignment: .leading)
        .help(
          "macOS memory pressure for this Mac. Warning or Critical means there is less room for new work."
        )
    }.padding(.horizontal, 20).padding(.vertical, 15)
      .accessibilityElement(children: .ignore).accessibilityLabel(
        health.summary + ", GPU " + (gpu.map { "\($0)%" } ?? "unavailable"))
  }
  private func metric(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(name).font(.callout).foregroundStyle(.secondary)
      Text(value).font(.system(size: 19, weight: .semibold)).monospacedDigit()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
