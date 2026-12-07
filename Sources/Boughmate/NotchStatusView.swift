import SwiftUI

struct NotchStatusView: View {
    @ObservedObject var status: SystemStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let cardHeight: CGFloat = 104
    private static let spacing: CGFloat = 10
    private static let bottomInset: CGFloat = 16
    static let contentHeight = cardHeight * 2 + spacing + bottomInset

    var body: some View {
        let snapshot = status.snapshot
        let memory = snapshot?.memory
        let memoryUsage = memory.map { Double($0.used) / Double($0.total) }
        let battery = snapshot?.battery
        let batteryTone = StatusTone.battery(battery)
        let thermal = snapshot?.thermal
        let disk = snapshot?.disk
        let diskTone = StatusTone.disk(disk)

        Grid(horizontalSpacing: Self.spacing, verticalSpacing: Self.spacing) {
            GridRow {
                metric("CPU", icon: "cpu", value: Self.percent(snapshot?.cpu),
                       tone: snapshot?.cpu == nil ? .unavailable : .normal, fraction: snapshot?.cpu)
                metric("記憶體", icon: "memorychip", value: Self.percent(memoryUsage),
                       tone: memory == nil ? .unavailable : .normal, fraction: memoryUsage,
                       detail: memory.map(Self.memoryValue))
                metric("磁碟", icon: "internaldrive", value: disk.map { Self.bytes($0.free) } ?? "—",
                       tone: diskTone, fraction: disk?.usedFraction,
                       detail: disk.map { diskTone.isAlert ? "空間不足" : "可用 · 共 \(Self.bytes($0.total))" })
            }
            GridRow {
                networkMetric(snapshot?.network)
                metric("電池", icon: battery?.isCharging == true ? "bolt.fill" : "battery.50percent",
                       value: Self.percent(battery?.fraction), tone: batteryTone,
                       fraction: battery?.fraction,
                       detail: battery?.isCharging == true ? "充電中" : (batteryTone.isAlert ? "電量偏低" : nil))
                metric("散熱", icon: "thermometer.medium",
                       value: thermal.map(Self.thermalLabel) ?? "—", tone: .thermal(thermal))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Self.bottomInset)
    }

    private func metric(_ title: String, icon: String, value: String, tone: StatusTone,
                        fraction: Double? = nil, detail: String? = nil) -> some View {
        card(title, icon: icon, tone: tone) {
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
            if let detail {
                Text(detail)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.72))
            }
            Spacer(minLength: 0)
            if let fraction {
                Capsule()
                    .fill(.white.opacity(0.14))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tone.tint)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: fraction)
                    }
                    .clipShape(Capsule())
                    .frame(height: 4)
                    .accessibilityHidden(true)
            }
        }
    }

    private func networkMetric(_ rate: SystemStatus.NetworkRate?) -> some View {
        card("網路", icon: "network", tone: rate == nil ? .unavailable : .normal) {
            networkRate(rate?.download, direction: "下載", icon: "arrow.down")
            networkRate(rate?.upload, direction: "上傳", icon: "arrow.up")
        }
    }

    private func networkRate(_ bytesPerSecond: Double?, direction: String, icon: String) -> some View {
        let value = bytesPerSecond.map { "\(Self.bytes(UInt64($0.rounded())))/s" } ?? "—"
        return Label(value, systemImage: icon)
            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .accessibilityLabel("\(direction) \(value)")
    }

    private func card<Content: View>(_ title: String, icon: String, tone: StatusTone,
                                    @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        return VStack(alignment: .leading, spacing: 5) {
            Label {
                Text(title)
                    .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(tone.tint)
            }
            .font(.system(size: 11, weight: .semibold))
            content()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.78)
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.cardHeight, alignment: .top)
        .background {
            shape.fill(tone.cardFill)
                .overlay { shape.strokeBorder(tone.cardBorder) }
        }
        .accessibilityElement(children: .combine)
    }

    fileprivate static func bytes<T: BinaryInteger>(_ bytes: T) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .decimal)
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
}

extension StatusTone {
    var tint: Color {
        switch self {
        case .unavailable: .white.opacity(0.55)
        case .normal: Color(red: 0.48, green: 0.86, blue: 0.64)
        case .warning: Color(red: 1, green: 0.81, blue: 0.38)
        case .critical: Color(red: 1, green: 0.43, blue: 0.47)
        }
    }

    var valueColor: Color { isAlert ? tint : .white }
    var cardFill: Color { tint.opacity(isAlert ? 0.13 : 0.08) }
    var cardBorder: Color { tint.opacity(isAlert ? 0.40 : 0.18) }
}

enum CompactStatusDetail: Comparable {
    case icon, value, labeled, progress

    init(width: CGFloat, height: CGFloat) {
        if width < 40 || height < 30 {
            self = .icon
        } else if width < 62 || height < 44 {
            self = .value
        } else {
            self = height >= 62 ? .progress : .labeled
        }
    }
}

struct CompactStatusSummary: View {
    @ObservedObject var status: SystemStatus
    let metrics: [CompactStatusMetric]
    let cameraWidth: CGFloat
    let contentHeight: CGFloat
    var previewSample: SystemStatus.Snapshot?

    var body: some View {
        GeometryReader { geometry in
            if cameraWidth > 0 {
                let sideWidth = max(0, (geometry.size.width - cameraWidth) / 2)
                let split = (metrics.count + 1) / 2
                HStack(spacing: 0) {
                    metricRow(metrics.prefix(split), cellWidth: cellWidth(for: split, width: sideWidth))
                        .frame(width: sideWidth)
                    Color.clear.frame(width: cameraWidth).accessibilityHidden(true)
                    metricRow(metrics.dropFirst(split), cellWidth: cellWidth(for: split, width: sideWidth))
                        .frame(width: sideWidth)
                }
                .frame(maxHeight: .infinity)
            } else {
                metricRow(metrics[...], cellWidth: cellWidth(for: metrics.count, width: geometry.size.width))
                    .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 8)
    }

    private func cellWidth(for count: Int, width: CGFloat) -> CGFloat {
        (width - CGFloat(max(0, count - 1)) * 4) / CGFloat(max(1, count))
    }

    private func metricRow(_ metrics: ArraySlice<CompactStatusMetric>, cellWidth: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(metrics) { metric in
                let minimumValueWidth: CGFloat = metric == .disk || metric == .network ? 72 : 40
                let detail: CompactStatusDetail = cellWidth < minimumValueWidth
                    ? .icon
                    : .init(width: cellWidth, height: contentHeight)
                metricView(metric, snapshot: previewSample ?? status.snapshot, detail: detail)
            }
        }
    }

    @ViewBuilder
    private func metricView(_ metric: CompactStatusMetric, snapshot: SystemStatus.Snapshot?, detail: CompactStatusDetail) -> some View {
        switch metric {
        case .cpu:
            let cpu = snapshot?.cpu
            metricValue(metric, value: NotchStatusView.percent(cpu), tone: cpu == nil ? .unavailable : .normal, detail: detail, fraction: cpu)
        case .memory:
            let usage = snapshot?.memory.map { Double($0.used) / Double($0.total) }
            metricValue(metric, value: NotchStatusView.percent(usage), tone: usage == nil ? .unavailable : .normal, detail: detail, fraction: usage)
        case .battery:
            let battery = snapshot?.battery
            metricValue(metric, value: NotchStatusView.percent(battery?.fraction), tone: .battery(battery),
                        detail: detail, fraction: battery?.fraction, icon: battery?.isCharging == true ? "bolt.fill" : nil)
        case .thermal:
            metricValue(metric, value: snapshot.map { NotchStatusView.thermalLabel($0.thermal) } ?? "—",
                        tone: .thermal(snapshot?.thermal), detail: detail)
        case .disk:
            metricValue(metric, value: snapshot?.disk.map { NotchStatusView.bytes($0.free) } ?? "—",
                        tone: .disk(snapshot?.disk), detail: detail, fraction: snapshot?.disk?.usedFraction)
        case .network:
            let rate = snapshot?.network
            metricColumn(metric, tone: rate == nil ? .unavailable : .normal, detail: detail,
                         showsIconWithValue: false) {
                networkRate(rate?.download, direction: "下載", icon: "arrow.down")
                networkRate(rate?.upload, direction: "上傳", icon: "arrow.up")
            }
        }
    }

    private func networkRate(_ bytesPerSecond: Double?, direction: String, icon: String) -> some View {
        let value = bytesPerSecond.map { "\(NotchStatusView.bytes(UInt64($0.rounded())))/s" } ?? "—"
        return Label(value, systemImage: icon)
            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .accessibilityLabel("\(direction) \(value)")
    }

    private func metricValue(_ metric: CompactStatusMetric, value: String, tone: StatusTone,
                             detail: CompactStatusDetail, fraction: Double? = nil, icon: String? = nil) -> some View {
        metricColumn(metric, tone: tone, detail: detail, icon: icon) {
            Text(value)
                .font(.system(size: detail == .value ? 14 : 17, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
                .accessibilityLabel(detail == .value ? "\(metric.title) \(value)" : value)
            if detail == .progress, let fraction {
                Capsule()
                    .fill(.white.opacity(0.16))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tone.tint).scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 6)
                    .accessibilityHidden(true)
            }
        }
    }

    private func metricColumn<Content: View>(
        _ metric: CompactStatusMetric, tone: StatusTone, detail: CompactStatusDetail, icon: String? = nil,
        showsIconWithValue: Bool = true, @ViewBuilder content: () -> Content
    ) -> some View {
        let symbol = icon ?? metric.icon
        return VStack(spacing: 2) {
            if detail >= .labeled {
                Label {
                    Text(metric == .disk ? "可用空間" : metric.title)
                        .foregroundStyle(.white.opacity(0.72))
                } icon: {
                    Image(systemName: symbol)
                        .foregroundStyle(tone.tint)
                }
                .font(.system(size: 10, weight: .semibold))
            } else if detail == .icon || showsIconWithValue {
                Image(systemName: symbol)
                    .font(.system(size: detail == .icon && contentHeight < 20 ? 10 : 12, weight: .semibold))
                    .foregroundStyle(tone.tint)
                    .accessibilityLabel(metric.title)
                    .accessibilityHidden(detail != .icon)
            }
            if detail != .icon {
                content()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
