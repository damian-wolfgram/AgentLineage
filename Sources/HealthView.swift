import SwiftUI

struct HealthView: View {
  let health: Health
  var pressureColor: Color {
    switch health.pressure {
    case .normal: return green
    case .warning: return .orange
    case .critical: return .red
    case .unknown: return .secondary
    }
  }
  var body: some View {
    HStack(spacing: 16) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Text("CPU").font(.caption.weight(.medium)).foregroundStyle(.secondary)
          Text(health.percent).font(.title3.weight(.semibold)).monospacedDigit()
        }.frame(width: 52, alignment: .leading)
        GeometryReader { geo in
          let w = geo.size.width / 20
          ZStack(alignment: .bottomLeading) {
            ForEach(0..<20, id: \.self) { i in
              let index = i + health.samples.count - 20
              let value = index < 0 ? 0 : health.samples[index]
              RoundedRectangle(cornerRadius: 1.5)
                .fill(
                  index < 0 ? Color.secondary.opacity(0.18) : accent.opacity(i == 19 ? 1 : 0.65)
                )
                .frame(width: max(1, w - 2), height: max(2, geo.size.height * CGFloat(value) / 100))
                .offset(x: CGFloat(i) * w)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }.frame(height: 30).accessibilityHidden(true)
      }.frame(maxWidth: .infinity, alignment: .leading)
        .help(
          "Total CPU across all cores. Each bar represents about three seconds, newest on the right."
        )
      Divider().frame(height: 32)
      VStack(alignment: .leading, spacing: 3) {
        Text("Memory pressure").font(.caption.weight(.medium)).foregroundStyle(.secondary)
        HStack(spacing: 6) {
          Image(systemName: health.pressure.symbol).foregroundStyle(pressureColor)
          Text(health.pressure.rawValue).font(.callout.weight(.semibold))
        }
      }.frame(width: 155, alignment: .leading)
        .help(
          "macOS memory pressure for this Mac. Warning or Critical means there is less room for new work."
        )
    }.padding(.horizontal, 20).padding(.vertical, 10)
      .accessibilityElement(children: .ignore).accessibilityLabel(health.summary)
  }
}
