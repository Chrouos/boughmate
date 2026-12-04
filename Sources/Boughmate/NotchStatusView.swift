import SwiftUI

struct NotchStatusView: View {
    @ObservedObject var status: SystemStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sky = Color(red: 0.51, green: 0.79, blue: 1)
    private let lilac = Color(red: 0.80, green: 0.68, blue: 1)
    private let mint = Color(red: 0.53, green: 0.94, blue: 0.76)
    private let peach = Color(red: 1, green: 0.71, blue: 0.56)

    var body: some View {
        let snapshot = status.snapshot
        let memory = snapshot?.memory
        let battery = snapshot?.battery
        let thermal = snapshot?.thermal

        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                metric("CPU", icon: "cpu", value: Self.percent(snapshot?.cpu), tint: sky, fraction: snapshot?.cpu)
                metric("記憶體", icon: "memorychip", value: memory.map(Self.memoryValue) ?? "—", tint: lilac,
                       fraction: memory.map { Double($0.used) / Double($0.total) })
            }
            GridRow {
                metric(battery?.isCharging == true ? "電池 · 充電中" : "電池",
                       icon: battery?.isCharging == true ? "bolt.fill" : "battery.50percent",
                       value: Self.percent(battery?.fraction), tint: mint, fraction: battery?.fraction)
                metric("散熱", icon: thermal == .nominal ? "face.smiling" : "thermometer.medium",
                       value: thermal.map(Self.thermalLabel) ?? "—", tint: thermal.map(thermalTint) ?? peach)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func metric(_ title: String, icon: String, value: String, tint: Color,
                        fraction: Double? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(tint)
                    Text(value)
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.72)
                }
                .lineLimit(1)
            }
            if let fraction {
                Capsule()
                    .fill(tint.opacity(0.16))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: fraction)
                    }
                    .clipShape(Capsule())
                    .frame(height: 4)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .background {
            shape.fill(tint.opacity(0.08))
                .overlay { shape.strokeBorder(tint.opacity(0.14)) }
        }
        .accessibilityElement(children: .combine)
    }

    static func percent(_ fraction: Double?) -> String {
        fraction?.formatted(.percent.precision(.fractionLength(0))) ?? "—"
    }

    static func memoryValue(_ memory: SystemStatus.Memory) -> String {
        let gibibyte = 1_073_741_824.0
        let used = (Double(memory.used) / gibibyte).formatted(.number.precision(.fractionLength(1)))
        let total = (Double(memory.total) / gibibyte).formatted(.number.precision(.fractionLength(0...1)))
        return "\(used)/\(total) GiB"
    }

    static func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "正常"
        case .fair: "升溫"
        case .serious: "偏熱"
        case .critical: "過熱"
        @unknown default: "—"
        }
    }

    private func thermalTint(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: peach
        case .fair: .yellow
        case .serious: .orange
        case .critical: Color(red: 1, green: 0.48, blue: 0.50)
        @unknown default: .white
        }
    }
}

struct CompactStatusLabel: View {
    @ObservedObject var status: SystemStatus
    let content: CompactContent

    var body: some View {
        Label {
            Text("\(content.title) \(value)")
                .monospacedDigit()
                .lineLimit(1)
        } icon: {
            Image(systemName: icon)
        }
    }

    private var icon: String {
        switch content {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.50percent"
        case .thermal: "thermometer.medium"
        case .lyrics, .title, .none: "waveform"
        }
    }

    private var value: String {
        let snapshot = status.snapshot
        switch content {
        case .cpu: return NotchStatusView.percent(snapshot?.cpu)
        case .memory: return snapshot?.memory.map(NotchStatusView.memoryValue) ?? "—"
        case .battery: return NotchStatusView.percent(snapshot?.battery?.fraction)
        case .thermal: return snapshot.map { NotchStatusView.thermalLabel($0.thermal) } ?? "—"
        case .lyrics, .title, .none: return ""
        }
    }
}
