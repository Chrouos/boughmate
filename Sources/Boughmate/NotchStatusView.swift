import AppKit
import SwiftUI

/// The system tool each Status card opens. A pane or app that cannot open is skipped without a
/// message, since the card is only a shortcut to it.
enum SystemDestination: CaseIterable {
    case activityMonitor, storage, network, battery

    /// The tooltip and VoiceOver hint, naming where a click goes.
    var title: String {
        switch self {
        case .activityMonitor: "在活動監視器中查看"
        case .storage: "打開系統設定的儲存空間"
        case .network: "打開系統設定的網路"
        case .battery: "打開系統設定的電池"
        }
    }

    var url: URL? {
        switch self {
        case .activityMonitor: NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor")
        case .storage: URL(string: "x-apple.systempreferences:com.apple.settings.Storage")
        case .network: URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")
        case .battery: URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")
        }
    }

    func open() {
        guard let url else { return }
        NSWorkspace.shared.open(url)
    }
}

struct NotchStatusView: View {
    static let tint = Color(red: 0.51, green: 0.79, blue: 1)

    @ObservedObject var status: SystemStatus
    let fanControl: FanControl
    var language: SettingsLanguage = .traditionalChinese
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let cardHeight: CGFloat = 104
    private static let spacing: CGFloat = 10
    private static let bottomInset: CGFloat = 16

    /// A Mac with fans gets a row for them under the cards.
    static func contentHeight(showsFans: Bool) -> CGFloat {
        cardHeight * 2 + spacing + bottomInset + (showsFans ? spacing + FanRow.height : 0)
    }

    var body: some View {
        let snapshot = status.snapshot
        let history = status.history
        let memory = snapshot?.memory
        let memoryUsage = memory?.usedFraction
        let battery = snapshot?.battery
        let batteryTone = StatusTone.battery(battery)
        let thermal = snapshot?.thermal
        let disk = snapshot?.disk
        let diskTone = StatusTone.disk(disk)
        let cpuTone: StatusTone = snapshot?.cpu == nil ? .unavailable : .normal
        let memoryTone: StatusTone = memory == nil ? .unavailable : .normal
        let cpuHistory = history.compactMap(\.cpu)

        Grid(horizontalSpacing: Self.spacing, verticalSpacing: Self.spacing) {
            GridRow {
                metric("CPU", icon: "cpu", value: Self.percent(snapshot?.cpu), tone: cpuTone,
                       fraction: snapshot?.cpu,
                       detail: cpuHistory.isEmpty ? nil : language.format(
                           "平均 %@", Self.percent(cpuHistory.reduce(0, +) / Double(cpuHistory.count))),
                       trend: [.init(values: cpuHistory, color: cpuTone.tint)], destination: .activityMonitor)
                metric("記憶體", icon: "memorychip", value: Self.percent(memoryUsage), tone: memoryTone,
                       fraction: memoryUsage, detail: memory.map(Self.memoryValue),
                       trend: [.init(values: history.compactMap { $0.memory?.usedFraction },
                                     color: memoryTone.tint)],
                       destination: .activityMonitor)
                // Like the battery, the bar shows what is left, so a nearly full disk is a short red bar.
                metric("磁碟", icon: "internaldrive", value: disk.map { Self.diskSpace($0.free) } ?? "—",
                       tone: diskTone, fraction: disk?.freeFraction,
                       detail: disk.map { diskTone.isAlert ? language.text("空間不足") :
                           language.format("可用 · 共 %@", Self.diskSpace($0.total)) },
                       destination: .storage)
            }
            GridRow {
                networkMetric(snapshot?.network, history: history)
                metric("電池", icon: battery?.isCharging == true ? "bolt.fill" : "battery.50percent",
                       value: Self.percent(battery?.fraction), tone: batteryTone,
                       fraction: battery?.fraction,
                       detail: batteryTone.isAlert ? language.text("電量偏低") :
                           battery.map { Self.powerLabel($0, language: language) },
                       destination: .battery)
                metric("散熱", icon: "thermometer.medium",
                       value: Self.thermalValue(snapshot, language: language), tone: .thermal(thermal),
                       detail: thermal.map { language.text(Self.thermalDetail($0)) },
                       steps: thermal.map(Self.thermalLevel), destination: .activityMonitor)
            }
            if fanControl.hasFans {
                FanRow(control: fanControl, fans: snapshot?.fans ?? [], language: language)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Self.bottomInset)
    }

    /// A card's reading: the value with its detail below, a trend beside them when there is
    /// history, and the bar or the thermal steps along the bottom.
    private func metric(_ title: String, icon: String, value: String, tone: StatusTone,
                        fraction: Double? = nil, detail: String? = nil, trend: [Sparkline.Series]? = nil,
                        steps: Int? = nil, destination: SystemDestination) -> some View {
        card(title, icon: icon, tone: tone, destination: destination) {
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(value)
                        .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(tone.valueColor)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
                    }
                }
                .layoutPriority(1)
                if let trend {
                    Sparkline(series: trend, fixedMaximum: 1)
                        .frame(height: 30)
                        .frame(maxWidth: .infinity)
                }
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
            } else if let steps {
                HStack(spacing: 3) {
                    ForEach(1...4, id: \.self) { step in
                        Capsule().fill(step <= steps ? tone.tint : .white.opacity(0.14))
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }
        }
    }

    private func networkMetric(_ rate: SystemStatus.NetworkRate?, history: [SystemStatus.Snapshot]) -> some View {
        card("網路", icon: "network", tone: rate == nil ? .unavailable : .normal, destination: .network) {
            NetworkRateLabel(bytesPerSecond: rate?.download, direction: .download, fontSize: 14, language: language)
            NetworkRateLabel(bytesPerSecond: rate?.upload, direction: .upload, fontSize: 14, language: language)
            Sparkline(series: [
                .init(values: history.compactMap { $0.network?.download }, color: NetworkRateLabel.Direction.download.color),
                .init(values: history.compactMap { $0.network?.upload }, color: NetworkRateLabel.Direction.upload.color)
            ], fixedMaximum: nil)
            .frame(maxHeight: .infinity)
        }
    }

    /// Each card is a shortcut to the system tool behind its reading. Without the button, a click
    /// would fall through to the panel and collapse it.
    private func card<Content: View>(_ title: String, icon: String, tone: StatusTone, destination: SystemDestination,
                                    @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        let hint = language.text(destination.title)
        return Button(action: destination.open) {
            VStack(alignment: .leading, spacing: 5) {
                Label {
                    Text(language.text(title))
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
            .hoverHighlight(shape, hover: 0.05, onTop: true)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .help(hint)
        .accessibilityHint(hint)
    }

    static func bytes<T: BinaryInteger>(_ bytes: T) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .decimal)
    }

    /// Disk space in whole gigabytes or terabytes, with one decimal below ten, rounded down so
    /// free space is never overstated. Every view uses it, so the reading matches everywhere and
    /// does not flicker in the last digits as files come and go.
    static func diskSpace(_ bytes: UInt64) -> String {
        let gigabyte: UInt64 = 1_000_000_000
        let terabyte = 1_000 * gigabyte
        guard bytes >= gigabyte else { return Self.bytes(bytes) }
        let unit = bytes >= terabyte ? terabyte : gigabyte
        let step = bytes >= 10 * unit ? unit : unit / 10
        return Self.bytes(bytes - bytes % step)
    }

    static func percent(_ fraction: Double?) -> String {
        fraction?.formatted(.percent.precision(.fractionLength(0))) ?? "—"
    }

    /// Memory counts in binary units but reads "GB", as in Activity Monitor and About This Mac,
    /// so a 16 GB Mac shows 16 and the unit matches the disk and network readings beside it.
    static func memoryValue(_ memory: SystemStatus.Memory) -> String {
        let gibibyte = 1_073_741_824.0
        let used = (Double(memory.used) / gibibyte).formatted(.number.precision(.fractionLength(1)))
        let total = (Double(memory.total) / gibibyte).formatted(.number.precision(.fractionLength(0...1)))
        return "\(used)/\(total) GB"
    }

    static func powerLabel(_ battery: SystemStatus.Battery, language: SettingsLanguage) -> String {
        if battery.isCharging { return language.text("充電中") }
        return language.text(battery.isPluggedIn ? "已接上電源" : "使用電池")
    }

    /// The processor's temperature, or in words where this Mac's cannot be read.
    static func thermalValue(_ snapshot: SystemStatus.Snapshot?, language: SettingsLanguage) -> String {
        guard let snapshot else { return "—" }
        return snapshot.temperature.map { "\(Int($0))°C" } ?? language.text(thermalLabel(snapshot.thermal))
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

    /// What the state means for the Mac, in the words of the Status card.
    static func thermalDetail(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "效能未受限制"
        case .fair: "溫度略高，效能尚未受限"
        case .serious, .critical: "系統正在降速以散熱"
        @unknown default: "—"
        }
    }

    /// One to four steps, filled as the Mac warms up.
    static func thermalLevel(_ state: ProcessInfo.ThermalState) -> Int {
        switch state {
        case .nominal: 1
        case .fair: 2
        case .serious: 3
        case .critical: 4
        @unknown default: 0
        }
    }
}

extension StatusTone {
    var tint: Color {
        switch self {
        case .unavailable: .white.opacity(0.55)
        case .normal: NotchStatusView.tint
        case .ample: NotchAIUsageView.tint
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

struct CompactStatusLayout {
    let metrics: [CompactStatusMetric]
    let cameraWidth: CGFloat

    var hasCamera: Bool { cameraWidth > 0 }
    var leading: CompactStatusMetric? { hasCamera ? metrics.first : nil }
    var trailing: CompactStatusMetric? { hasCamera ? metrics.dropFirst().first : nil }
    var supplemental: [CompactStatusMetric] { hasCamera ? Array(metrics.dropFirst(2)) : metrics }

    private var rowCount: CGFloat {
        CGFloat(hasCamera ? max(0, metrics.count - 2) : metrics.count)
    }

    var minimumWidth: CGFloat {
        let count = rowCount
        let rowWidth = count * 22 + max(0, count - 1) * 4 + 16
        return max(hasCamera ? cameraWidth + 2 * (22 + 16) : 0, rowWidth)
    }

    /// What one side of the camera needs for a full reading. Two network rates as long as
    /// "999.9 MB/s" are wider than any other reading.
    static func sideWidth(for metric: CompactStatusMetric) -> CGFloat { metric == .network ? 80 : 64 }

    /// Both sides take the wider one's width, so the camera stays centred.
    var automaticWidth: CGFloat {
        let side = [leading, trailing].compactMap { $0 }.map(Self.sideWidth).max() ?? 0
        return max(hasCamera ? cameraWidth + 2 * side : 0, rowCount * 80)
    }
}

/// The AI quotas the collapsed summary can show beside the system readings.
struct CompactAIReadings {
    var codex: [AIUsageWindow] = []
    var claude: [AIUsageWindow] = []
    /// The moment the readings are shown for; a new value makes the summary redraw.
    var now = Date.now

    /// The window closest to running out. Claude Code only reports during a session, so its
    /// readings past their reset are dropped rather than shown as current.
    func tightest(_ metric: CompactStatusMetric, at date: Date) -> AIUsageWindow? {
        let windows = metric == .codex ? codex : claude.filter { !$0.isExpired(at: date) }
        return windows.max { $0.usedPercent < $1.usedPercent }
    }
}

struct CompactStatusPreview: View {
    static let supplementalPadding: CGFloat = 5

    let status: SystemStatus
    let layout: CompactStatusLayout
    let cameraInset: CGFloat
    let rowHeight: CGFloat
    let showsSupplemental: Bool
    var supplementalAnimation: Animation?
    var previewSample: SystemStatus.Snapshot?
    var aiReadings = CompactAIReadings()
    var language: SettingsLanguage = .traditionalChinese
    var swapMetrics: ((CompactStatusMetric, CompactStatusMetric) -> Bool)?

    @GestureState private var drag: MetricDrag?

    private struct MetricSlot {
        let metric: CompactStatusMetric
        let bounds: CGRect
        let besideCamera: Bool
    }

    private struct MetricDrag {
        let source: MetricSlot
        let target: CompactStatusMetric?
        let translation: CGSize
    }

    var body: some View {
        GeometryReader { geometry in
            if let swapMetrics, layout.metrics.count > 1 {
                let slots = metricSlots(in: geometry.size)
                panelContent(width: geometry.size.width)
                    .clipped()
                    .contentShape(Rectangle())
                    .gesture(reorderGesture(slots: slots, swapMetrics: swapMetrics))
                    .overlay {
                        if let drag {
                            row([drag.source.metric], besideCamera: drag.source.besideCamera, lifted: true)
                                .frame(width: drag.source.bounds.width, height: drag.source.bounds.height)
                                .background(.black, in: RoundedRectangle(cornerRadius: 7))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.3))
                                }
                                .position(x: drag.source.bounds.midX + drag.translation.width,
                                          y: drag.source.bounds.midY + drag.translation.height)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            } else {
                panelContent(width: geometry.size.width)
                    .clipped()
            }
        }
    }

    private func metricSlots(in size: CGSize) -> [MetricSlot] {
        var slots: [MetricSlot] = []
        if layout.hasCamera {
            let sideWidth = max(0, (size.width - layout.cameraWidth) / 2)
            if let metric = layout.leading {
                slots.append(.init(metric: metric, bounds: CGRect(x: 0, y: 0, width: sideWidth, height: cameraInset),
                                   besideCamera: true))
            }
            if let metric = layout.trailing {
                slots.append(.init(metric: metric, bounds: CGRect(x: size.width - sideWidth, y: 0,
                                                                width: sideWidth, height: cameraInset),
                                   besideCamera: true))
            }
            guard showsSupplemental else { return slots }
        }
        let metrics = layout.supplemental
        guard !metrics.isEmpty else { return slots }
        let width = size.width / CGFloat(metrics.count)
        let top = layout.hasCamera ? cameraInset + Self.supplementalPadding : 0
        let height = layout.hasCamera ? rowHeight : size.height
        for (index, metric) in metrics.enumerated() {
            slots.append(.init(metric: metric, bounds: CGRect(x: CGFloat(index) * width, y: top,
                                                            width: width, height: height),
                               besideCamera: false))
        }
        return slots
    }

    private func reorderGesture(slots: [MetricSlot], swapMetrics: @escaping (CompactStatusMetric, CompactStatusMetric) -> Bool) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .updating($drag) { value, state, _ in
                guard let source = slots.first(where: { $0.bounds.contains(value.startLocation) }) else { return }
                let target = slots.first { $0.metric != source.metric && $0.bounds.contains(value.location) }
                state = MetricDrag(source: source, target: target?.metric, translation: value.translation)
            }
            .onEnded { value in
                guard let source = slots.first(where: { $0.bounds.contains(value.startLocation) }),
                      let target = slots.first(where: { $0.bounds.contains(value.location) }) else { return }
                _ = swapMetrics(source.metric, target.metric)
            }
    }

    @ViewBuilder
    private func panelContent(width: CGFloat) -> some View {
        if layout.hasCamera {
            let sideWidth = max(0, (width - layout.cameraWidth) / 2)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    side(layout.leading).frame(width: sideWidth)
                    Color.clear.frame(width: layout.cameraWidth)
                        .accessibilityHidden(true)
                    side(layout.trailing).frame(width: sideWidth)
                }
                .frame(height: cameraInset)
                if !layout.supplemental.isEmpty {
                    row(layout.supplemental)
                        .frame(height: rowHeight)
                        .padding(.vertical, Self.supplementalPadding)
                        .opacity(showsSupplemental ? 1 : 0)
                        .animation(supplementalAnimation, value: showsSupplemental)
                        .accessibilityHidden(!showsSupplemental)
                }
            }
        } else {
            row(layout.supplemental)
        }
    }

    @ViewBuilder
    private func side(_ metric: CompactStatusMetric?) -> some View {
        if let metric {
            row([metric], besideCamera: true)
        } else {
            Color.clear.accessibilityHidden(true)
        }
    }

    private func row(_ metrics: [CompactStatusMetric], besideCamera: Bool = false, lifted: Bool = false) -> some View {
        CompactStatusSummary(status: status, metrics: metrics, previewSample: previewSample,
                             aiReadings: aiReadings, language: language, besideCamera: besideCamera, editableOrder: layout.metrics,
                             swapMetrics: lifted ? nil : swapMetrics,
                             draggedMetric: lifted ? nil : drag?.source.metric,
                             highlightedMetric: lifted ? nil : drag?.target)
    }
}

struct CompactStatusSummary: View {
    @ObservedObject var status: SystemStatus
    let metrics: [CompactStatusMetric]
    var cameraInset: CGFloat = 0
    var previewSample: SystemStatus.Snapshot?
    var aiReadings = CompactAIReadings()
    var language: SettingsLanguage = .traditionalChinese
    var besideCamera = false
    var editableOrder: [CompactStatusMetric] = []
    var swapMetrics: ((CompactStatusMetric, CompactStatusMetric) -> Bool)?
    var draggedMetric: CompactStatusMetric?
    var highlightedMetric: CompactStatusMetric?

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
            let padding: CGFloat = besideCamera ? 4 : (contentHeight < 18 ? 6 : 8)
            let gaps = CGFloat(max(0, metrics.count - 1)) * spacing
            let cellWidth = max(0, (geometry.size.width - 2 * padding - gaps) / CGFloat(max(1, metrics.count)))
            let snapshot = previewSample ?? status.snapshot
            CompactStatusRowPlacement(cameraInset: cameraInset) {
                HStack(spacing: spacing) {
                    ForEach(metrics) { metric in
                        let content = metricView(metric, snapshot: snapshot,
                                                 layout: MetricLayout(metric: metric, width: cellWidth, height: contentHeight))
                            .frame(width: cellWidth)
                        if let swapMetrics, let index = editableOrder.firstIndex(of: metric) {
                            content
                                .frame(height: contentHeight)
                                .opacity(draggedMetric == metric ? 0.25 : 1)
                                .background {
                                    if highlightedMetric == metric {
                                        RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.17))
                                    }
                                }
                                .accessibilityAdjustableAction { direction in
                                    let neighbor = direction == .increment ? index + 1 : index - 1
                                    if editableOrder.indices.contains(neighbor) {
                                        _ = swapMetrics(metric, editableOrder[neighbor])
                                    }
                                }
                        } else {
                            content
                        }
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
            let usage = snapshot?.memory?.usedFraction
            metricValue(metric, value: NotchStatusView.percent(usage), tone: usage == nil ? .unavailable : .normal, layout: layout, fraction: usage)
        case .battery:
            let battery = snapshot?.battery
            metricValue(metric, value: NotchStatusView.percent(battery?.fraction), tone: .battery(battery),
                        layout: layout, fraction: battery?.fraction, icon: battery?.isCharging == true ? "bolt.fill" : nil)
        case .thermal:
            metricValue(metric, value: NotchStatusView.thermalValue(snapshot, language: language),
                        tone: .thermal(snapshot?.thermal), layout: layout)
        case .disk:
            metricValue(metric, value: snapshot?.disk.map { NotchStatusView.diskSpace($0.free) } ?? "—",
                        tone: .disk(snapshot?.disk), layout: layout, fraction: snapshot?.disk?.freeFraction)
        case .network:
            let rate = snapshot?.network
            let fontSize = 11 * min(1, layout.scale)
            metricColumn(metric, tone: rate == nil ? .unavailable : .normal, layout: layout,
                         showsIconWithValue: false) {
                VStack(alignment: .leading, spacing: 2) {
                    NetworkRateLabel(bytesPerSecond: rate?.download, direction: .download, fontSize: fontSize, language: language)
                        .fixedSize(horizontal: true, vertical: false)
                    NetworkRateLabel(bytesPerSecond: rate?.upload, direction: .upload, fontSize: fontSize, language: language)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .codex, .claude:
            // Like the AI Usage rings, the reading is what is left of the tightest window.
            let window = aiReadings.tightest(metric, at: aiReadings.now)
            let remaining = window.map { min(1, max(0, 1 - $0.usedPercent / 100)) }
            metricValue(metric, value: NotchStatusView.percent(remaining), tone: .codex(window?.usedPercent),
                        layout: layout, fraction: remaining)
        }
    }


    @ViewBuilder
    private func metricValue(_ metric: CompactStatusMetric, value: String, tone: StatusTone,
                             layout: MetricLayout, fraction: Double? = nil, icon: String? = nil) -> some View {
        if besideCamera {
            let reading = Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
            let symbol = Image(systemName: icon ?? metric.icon)
                .foregroundStyle(tone.tint)
            let smallSymbol = symbol.font(.system(size: 10, weight: .semibold))
            ViewThatFits {
                VStack(spacing: 1) {
                    HStack(spacing: 3) {
                        smallSymbol
                        Text(language.text(metric.title))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    reading
                }
                .fixedSize()
                VStack(spacing: 1) {
                    smallSymbol
                    reading
                }
                .fixedSize()
                reading.fixedSize()
                symbol.font(.system(size: layout.iconSize, weight: .semibold))
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(language.text(metric.title))
            .accessibilityValue(value)
        } else {
            let valueSize: CGFloat = layout.detail == .inline ? 12 : (layout.detail == .value ? 14 : 17)
            metricColumn(metric, tone: tone, layout: layout, icon: icon) {
                Text(value)
                    .font(.system(size: valueSize * layout.scale, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel(layout.detail < .labeled ? "\(language.text(metric.title)) \(value)" : value)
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
            .accessibilityLabel(language.text(metric.title))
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
                                    Text(language.text(metric == .disk ? "可用空間" : metric.title))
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

struct NetworkRateLabel: View {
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
    var language: SettingsLanguage = .traditionalChinese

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
        .accessibilityLabel("\(language.text(direction.title)) \(value)")
    }
}
