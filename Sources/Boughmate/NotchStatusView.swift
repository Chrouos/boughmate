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
            NetworkRateLabel(bytesPerSecond: rate?.download, direction: .download, fontSize: 14)
            NetworkRateLabel(bytesPerSecond: rate?.upload, direction: .upload, fontSize: 14)
        }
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
    case icon, inline, value, labeled, progress

    init(width: CGFloat, height: CGFloat) {
        if width < 40 || height < 16 {
            self = .icon
        } else if height < 30 {
            self = .inline
        } else if width < 56 || height < 44 {
            self = .value
        } else {
            self = height >= 62 ? .progress : .labeled
        }
    }
}

struct CompactStatusRowPlacement: Layout {
    let cameraInset: CGFloat

    static func centerY(panelHeight: CGFloat, rowHeight: CGFloat, cameraInset: CGFloat) -> CGFloat {
        let halfRow = rowHeight / 2
        return min(panelHeight - halfRow, max(panelHeight / 2, cameraInset + halfRow))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let row = subviews.first else { return }
        let rowHeight = row.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        let center = Self.centerY(panelHeight: bounds.height, rowHeight: rowHeight, cameraInset: cameraInset)
        row.place(at: CGPoint(x: bounds.midX, y: bounds.minY + center), anchor: .center,
                  proposal: ProposedViewSize(width: bounds.width, height: rowHeight))
    }
}

struct CompactStatusSummary: View {
    @ObservedObject var status: SystemStatus
    let metrics: [CompactStatusMetric]
    var cameraInset: CGFloat = 0
    var previewSample: SystemStatus.Snapshot?

    private struct MetricLayout {
        let detail: CompactStatusDetail
        let scale: CGFloat
        let iconSize: CGFloat

        init(metric: CompactStatusMetric, width: CGFloat, height: CGFloat) {
            let minimumValueWidth: CGFloat
            switch metric {
            case .disk: minimumValueWidth = 52
            case .network: minimumValueWidth = 60
            default: minimumValueWidth = 40
            }
            let minimumValueHeight: CGFloat = metric == .network ? 28 : 16
            detail = width < minimumValueWidth || height < minimumValueHeight
                ? .icon
                : CompactStatusDetail(width: width, height: height)
            scale = min(1.4, max(0.85, min(width / 76, height / 52)))
            // Icon-only cells grow with the available space so the thinnest strip stays legible.
            iconSize = min(18, max(11, height * 0.72), width * 0.72)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 4
            let contentHeight = max(0, geometry.size.height - cameraInset)
            let padding: CGFloat = contentHeight < 18 ? 6 : 8
            let gaps = CGFloat(max(0, metrics.count - 1)) * spacing
            let cellWidth = max(0, (geometry.size.width - 2 * padding - gaps) / CGFloat(max(1, metrics.count)))
            let snapshot = previewSample ?? status.snapshot
            CompactStatusRowPlacement(cameraInset: cameraInset) {
                HStack(spacing: spacing) {
                    ForEach(metrics) { metric in
                        metricView(metric, snapshot: snapshot,
                                   layout: MetricLayout(metric: metric, width: cellWidth, height: contentHeight))
                            .frame(width: cellWidth)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func metricView(_ metric: CompactStatusMetric, snapshot: SystemStatus.Snapshot?, layout: MetricLayout) -> some View {
        switch metric {
        case .cpu:
            let cpu = snapshot?.cpu
            metricValue(metric, value: NotchStatusView.percent(cpu), tone: cpu == nil ? .unavailable : .normal, layout: layout, fraction: cpu)
        case .memory:
            let usage = snapshot?.memory.map { Double($0.used) / Double($0.total) }
            metricValue(metric, value: NotchStatusView.percent(usage), tone: usage == nil ? .unavailable : .normal, layout: layout, fraction: usage)
        case .battery:
            let battery = snapshot?.battery
            metricValue(metric, value: NotchStatusView.percent(battery?.fraction), tone: .battery(battery),
                        layout: layout, fraction: battery?.fraction, icon: battery?.isCharging == true ? "bolt.fill" : nil)
        case .thermal:
            metricValue(metric, value: snapshot.map { NotchStatusView.thermalLabel($0.thermal) } ?? "—",
                        tone: .thermal(snapshot?.thermal), layout: layout)
        case .disk:
            metricValue(metric, value: snapshot?.disk.map { compactDiskSpace($0.free) } ?? "—",
                        tone: .disk(snapshot?.disk), layout: layout, fraction: snapshot?.disk?.usedFraction)
        case .network:
            let rate = snapshot?.network
            let fontSize = 11 * min(1, layout.scale)
            metricColumn(metric, tone: rate == nil ? .unavailable : .normal, layout: layout,
                         showsIconWithValue: false) {
                VStack(alignment: .leading, spacing: 2) {
                    NetworkRateLabel(bytesPerSecond: rate?.download, direction: .download, fontSize: fontSize)
                        .fixedSize(horizontal: true, vertical: false)
                    NetworkRateLabel(bytesPerSecond: rate?.upload, direction: .upload, fontSize: fontSize)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func compactDiskSpace(_ bytes: UInt64) -> String {
        let gigabyte: UInt64 = 1_000_000_000
        let terabyte = 1_000 * gigabyte
        guard bytes >= gigabyte else { return NotchStatusView.bytes(bytes) }
        let unit = bytes >= terabyte ? terabyte : gigabyte
        let step = bytes >= 10 * unit ? unit : unit / 10
        return NotchStatusView.bytes(bytes - bytes % step)
    }

    private func metricValue(_ metric: CompactStatusMetric, value: String, tone: StatusTone,
                             layout: MetricLayout, fraction: Double? = nil, icon: String? = nil) -> some View {
        let valueSize: CGFloat = layout.detail == .inline ? 12 : (layout.detail == .value ? 14 : 17)
        return metricColumn(metric, tone: tone, layout: layout, icon: icon) {
            Text(value)
                .font(.system(size: valueSize * layout.scale, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(layout.detail < .labeled ? "\(metric.title) \(value)" : value)
            if layout.detail == .progress, let fraction {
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
        _ metric: CompactStatusMetric, tone: StatusTone, layout: MetricLayout, icon: String? = nil,
        showsIconWithValue: Bool = true, @ViewBuilder content: () -> Content
    ) -> some View {
        let detail = layout.detail
        let symbol = icon ?? metric.icon
        let iconView = Image(systemName: symbol)
            .foregroundStyle(tone.tint)
        let fallback = iconView.font(.system(size: layout.iconSize, weight: .semibold))
            .accessibilityLabel(metric.title)
        let valueIcon = iconView.font(.system(size: 12 * layout.scale, weight: .semibold))
            .accessibilityHidden(true)
        return Group {
            if detail == .icon {
                fallback
            } else {
                ViewThatFits(in: .horizontal) {
                    if detail == .inline && showsIconWithValue {
                        HStack(spacing: 4) {
                            valueIcon
                            content()
                        }
                    } else {
                        VStack(spacing: 2) {
                            if detail >= .labeled {
                                Label {
                                    Text(metric == .disk ? "可用空間" : metric.title)
                                        .foregroundStyle(.white.opacity(0.72))
                                } icon: {
                                    iconView
                                }
                                .font(.system(size: 10 * layout.scale, weight: .semibold))
                                .fixedSize(horizontal: true, vertical: false)
                            } else if showsIconWithValue {
                                valueIcon
                            }
                            content()
                        }
                    }
                    fallback
                }
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct NetworkRateLabel: View {
    enum Direction {
        case download, upload

        var title: String { self == .download ? "下載" : "上傳" }
        var icon: String { self == .download ? "arrow.down" : "arrow.up" }
        var color: Color {
            switch self {
            case .download: Color(red: 0.40, green: 0.70, blue: 1)
            case .upload: Color(red: 1, green: 0.43, blue: 0.47)
            }
        }
    }

    let bytesPerSecond: Double?
    let direction: Direction
    let fontSize: CGFloat

    var body: some View {
        let value = bytesPerSecond.map { rate in
            let bytes = UInt64(rate.rounded())
            return bytes < 1_000 ? "\(bytes.formatted()) B/s" : "\(NotchStatusView.bytes(bytes))/s"
        } ?? "—"
        HStack(spacing: 5) {
            Image(systemName: direction.icon)
                .foregroundStyle(bytesPerSecond == nil ? StatusTone.unavailable.tint : direction.color)
                .frame(width: fontSize)
            Text(value).foregroundStyle(.white)
        }
        .font(.system(size: fontSize, weight: .semibold, design: .rounded).monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(direction.title) \(value)")
    }
}
