import SwiftUI

struct ResourcePanel: View {
  let data: Resources
  let cpu: Int?
  let history: [Int]
  @LocalState private var expanded = false
  @LocalState private var selection = 0
  private let teal = Color(red: 0.05, green: 0.61, blue: 0.58)
  static func size(_ mb: Int) -> String {
    mb < 1024 ? "\(mb) MB" : String(format: "%.2f GB", Double(mb) / 1024)
  }
  private func temp(_ n: Int?) -> String { n.map { "\($0) °C" } ?? "—" }
  private func metric(_ icon: String, _ title: String, _ value: String) -> some View {
    HStack(spacing: 4) {
      Image(systemName: icon).foregroundStyle(.secondary)
      Text(title).foregroundStyle(.secondary)
      Text(value).fontWeight(.semibold).monospacedDigit()
    }.font(.callout)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Button {
        expanded.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: expanded ? "chevron.down" : "chevron.right").foregroundStyle(.secondary)
            .frame(width: 10)
          Text("Resources").font(.callout.weight(.medium))
          Spacer()
          metric("cpu", "CPU", temp(data.cpuTemp))
          Spacer()
          metric("display", "GPU", temp(data.gpuTemp))
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help(
        "Show memory, hardware use and top apps. Temperatures average available sensors.")
      if expanded {
        HStack(spacing: 16) {
          graph("CPU", value: cpu, history: history, color: accent)
          graph("GPU", value: data.gpu, history: data.gpuHistory, color: teal)
        }
        if let m = data.memory {
          Divider()
          HStack {
            Text("Memory").fontWeight(.semibold)
            Spacer()
            Text(Self.size(m.used) + " / " + String(format: "%.0f GB", Double(m.total) / 1024))
              .monospacedDigit()
          }.font(.callout)
          plot(data.ramHistory, color: teal, height: 22).help("Memory in use over the last minute")
          HStack(spacing: 12) {
            amount("Wired", m.wired)
            amount("Compressed", m.compressed)
            amount("Cached files", m.cached)
            amount("Swap used", m.swap)
          }.help(
            "Used memory includes wired and compressed pages. Cached files are reclaimable. Swap is on disk."
          )
        }
        Divider()
        HStack {
          Text("Top apps").font(.callout.weight(.semibold))
          Spacer()
          if data.apps != nil {
            Picker("Resource", selection: $selection) {
              Text("CPU").tag(0)
              Text("GPU").tag(1)
              Text("Memory").tag(2)
            }.labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(width: 196)
          }
        }
        if let apps = data.apps {
          let list = selection == 0 ? apps.cpu : (selection == 1 ? apps.gpu : apps.memory)
          if list.isEmpty {
            Text("No activity reported for this interval").font(.caption).foregroundStyle(
              .secondary)
          }
          ForEach(list) { app in
            HStack(spacing: 8) {
              Text(app.name).lineLimit(1).truncationMode(.middle).frame(
                maxWidth: .infinity, alignment: .leading)
              if selection != 2 || data.memory != nil {
                let portion = app.fraction(memory: selection == 2, capacity: data.memory?.total)
                Capsule().fill(Color.secondary.opacity(0.16)).frame(width: 90, height: 5)
                  .overlay(alignment: .leading) {
                    Capsule().fill(selection == 0 ? accent : teal).frame(
                      width: 90 * portion, height: 5)
                  }.accessibilityHidden(true)
              }
              Text(
                selection == 2
                  ? Self.size(app.value) : String(format: "%.1f%%", Double(app.value) / 10)
              ).monospacedDigit().frame(width: 76, alignment: .trailing)
            }.font(.callout)
          }
          Text(
            [
              "Share of total CPU capacity", "GPU time can overlap across apps",
              "Estimated physical footprint by app",
            ][selection]
          )
          .font(.caption).foregroundStyle(.secondary)
        } else {
          Text("App sharing is off on this Mac. Enable it in that Mac’s Settings.").font(.caption)
            .foregroundStyle(.secondary)
        }
        Divider()
        HStack {
          Label(
            "Up \(data.uptime/86400)d \(data.uptime/3600%24)h \(data.uptime/60%60)m",
            systemImage: "clock")
          Spacer()
          if data.cpuTemp == nil || data.gpuTemp == nil { Text("— Sensor unavailable") }
        }.font(.caption).foregroundStyle(.secondary)
      }
    }.padding(10).background(Color.secondary.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
      .padding(.horizontal, 18).padding(.bottom, 9)
  }
  private func amount(_ label: String, _ value: Int?) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).foregroundStyle(.secondary)
      Text(value.map(Self.size) ?? "—").monospacedDigit().fontWeight(.medium)
    }.font(.caption).lineLimit(1).minimumScaleFactor(0.8).frame(
      maxWidth: .infinity, alignment: .leading)
  }
  private func graph(_ label: String, value: Int?, history: [Int], color: Color) -> some View {
    VStack(spacing: 5) {
      HStack {
        Text(label).foregroundStyle(.secondary)
        Spacer()
        Text(value.map { "\($0)%" } ?? "—").fontWeight(.medium)
      }.font(.caption)
      plot(history, color: color, height: 32)
    }
  }
  private func plot(_ history: [Int], color: Color, height: CGFloat) -> some View {
    Canvas { ctx, size in
      let w = size.width / 19
      var path = Path()
      for (i, n) in history.enumerated() {
        let p = CGPoint(
          x: CGFloat(20 - history.count + i) * w,
          y: 1 + (size.height - 2) * (1 - CGFloat(n) / 100))
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
      }
      if !history.isEmpty {
        ctx.stroke(path, with: .color(color), lineWidth: 1.8)
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.addLine(to: CGPoint(x: CGFloat(20 - history.count) * w, y: size.height))
        path.closeSubpath()
        ctx.fill(path, with: .color(color.opacity(0.12)))
      }
    }.frame(height: height).background(color.opacity(0.04), in: RoundedRectangle(cornerRadius: 4))
  }
}
