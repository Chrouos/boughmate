import SwiftUI

/// A system metric card whose layout follows its grid size: 2×1 compact, wide rows add a trend or meter,
/// tall cards lead with a large reading, and large cards add a full chart and details.
struct HomeMetricCard: View {
    let card: HomeLayout.Card
    let snapshot: SystemStatus.Snapshot?
    let history: [SystemStatus.Snapshot]
    let tone: StatusTone
    let title: String
    let value: String
    let fraction: Double?
    let language: SettingsLanguage

    private var kind: HomeLayout.Kind { card.kind }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let readingWidth: CGFloat = kind == .disk || kind == .network ? 110 : 90
            Group {
                if card.width == 1 {
                    narrow(width: size.width)
                } else if size.width >= readingWidth, size.height >= 96, card.height >= 2 {
                    if card.width >= 3, size.width >= readingWidth + 50 {
                        large
                    } else {
                        tall
                    }
                } else if size.width >= readingWidth + 50, size.height >= 44, card.width >= 3 {
                    wide
                } else {
                    compact
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: Layouts

    /// One column: the glyph over the short reading, centred, with a meter under it on taller
    /// cards. While editing, the buttons leave about half the width, so the reading shrinks to
    /// fit beside them; the icon alone only when even that is too narrow.
    private func narrow(width: CGFloat) -> some View {
        Group {
            if width >= Self.narrowReadingWidth {
            VStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tone.tint)
                Text(shortValue ?? value)
                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.narrowScale)
                if card.height >= 2, let fraction {
                    meter(fraction).frame(maxWidth: 34)
                        .padding(.top, 4)
                } else if card.height >= 2, kind == .thermal {
                    thermalSteps.frame(maxWidth: 34).frame(height: 6)
                        .padding(.top, 4)
                }
            }
            } else {
                icon
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The narrowest a one-column card shows its reading at, and how far the reading may shrink
    /// to get there; shared by every card that has a one-column layout.
    static let narrowReadingWidth: CGFloat = 26
    static let narrowScale: CGFloat = 0.6

    /// The full reading with its title, then without, then the short reading the same way, and the
    /// icon alone only when none of them fits.
    private var compact: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                icon
                reading(valueSize: 15)
            }
            .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 7) {
                icon
                primaryReading(valueSize: 15)
            }
            .fixedSize(horizontal: true, vertical: false)
            if let shortValue {
                HStack(spacing: 7) {
                    icon
                    reading(valueSize: 15, value: shortValue)
                }
                .fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 7) {
                    icon
                    primaryReading(valueSize: 15, value: shortValue)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            icon
        }
    }

    /// A shorter reading for when the full one does not fit beside the icon: memory in use as a
    /// share, as the status page shows it, instead of used and total in GB.
    private var shortValue: String? {
        kind == .memory ? fraction.map(NotchStatusView.percent) : nil
    }

    private var iconName: String {
        kind == .battery && snapshot?.battery?.isCharging == true ? "battery.100.bolt" : kind.icon
    }

    /// 3 columns: reading and a small trend; 4: the trend gains a caption; 5–6: a wider trend with the caption.
    private var wide: some View {
        HStack(spacing: 10) {
            icon
            reading(valueSize: card.width >= 5 ? 17 : 15)
                .layoutPriority(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                if card.width >= 4, let detail {
                    Text(detail)
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                accessory
            }
            .frame(maxWidth: CGFloat(card.width - 2) * 52, maxHeight: card.width >= 4 ? 38 : 30)
        }
    }

    private var tall: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                icon
                Spacer(minLength: 0)
                if let fraction, kind != .battery {
                    gauge(fraction).frame(width: 30, height: 30)
                }
            }
            Spacer(minLength: 0)
            if kind == .network {
                // Named like every other tall card; the two rates sit under the title.
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                    networkReadings(fontSize: 13)
                }
            } else {
                reading(valueSize: card.height >= 3 ? 24 : 20)
            }
            if card.height >= 3, let detail {
                Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
            }
            if let fraction, kind == .battery || kind == .disk {
                meter(fraction)
            } else if kind == .thermal {
                thermalSteps.frame(height: 6)
            }
        }
        .padding(.vertical, 9)
    }

    // The reading sits beside the title when both fit; otherwise it moves under it so neither is cut off.
    private var large: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    largeTitle
                    Spacer(minLength: 6)
                    largeValue(size: 22)
                }
                VStack(alignment: .leading, spacing: 4) {
                    largeTitle
                    largeValue(size: 18)
                }
            }
            accessory
                .frame(maxHeight: .infinity)
        }
        .padding(.vertical, 9)
    }

    private var largeTitle: some View {
        HStack(spacing: 8) {
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
                if let detail {
                    Text(detail).font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
    }

    @ViewBuilder
    private func largeValue(size: CGFloat) -> some View {
        if kind == .network {
            networkReadings(fontSize: 12).fixedSize()
        } else {
            Text(value)
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
                .lineLimit(1)
                .fixedSize()
        }
    }

    // MARK: Pieces

    private var icon: some View {
        Image(systemName: iconName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tone.tint)
            .frame(width: 27, height: 27)
            .background(tone.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
    }

    @ViewBuilder
    private func reading(valueSize: CGFloat, value: String? = nil) -> some View {
        if kind == .network {
            primaryReading(valueSize: valueSize)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
                primaryReading(valueSize: valueSize, value: value)
            }
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func primaryReading(valueSize: CGFloat, value: String? = nil) -> some View {
        if kind == .network {
            networkReadings(fontSize: 11)
        } else {
            Text(value ?? self.value)
                .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }

    private func networkReadings(fontSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            NetworkRateLabel(bytesPerSecond: snapshot?.network?.download, direction: .download,
                             fontSize: fontSize, language: language)
            NetworkRateLabel(bytesPerSecond: snapshot?.network?.upload, direction: .upload,
                             fontSize: fontSize, language: language)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    /// The trend or meter beside the reading on wide cards and under it on large ones.
    @ViewBuilder
    private var accessory: some View {
        switch kind {
        case .cpu, .memory:
            Sparkline(series: [.init(values: trend(kind), color: tone.tint)], fixedMaximum: 1)
        case .network:
            Sparkline(series: [
                .init(values: history.compactMap { $0.network?.download }, color: NetworkRateLabel.Direction.download.color),
                .init(values: history.compactMap { $0.network?.upload }, color: NetworkRateLabel.Direction.upload.color)
            ], fixedMaximum: nil)
        case .battery, .disk:
            VStack(alignment: .trailing, spacing: 4) {
                Spacer(minLength: 0)
                if let fraction { meter(fraction) }
            }
        case .thermal:
            VStack { Spacer(minLength: 0); thermalSteps.frame(height: 6) }
        case .music, .codex, .timer, .calendar, .keepAwake:
            EmptyView()
        }
    }

    private func meter(_ fraction: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(tone.tint.gradient)
                    .frame(width: max(6, geometry.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
    }

    private func gauge(_ fraction: Double) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(tone.tint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(2)
    }

    private var thermalSteps: some View {
        let level = switch snapshot?.thermal {
        case .nominal: 1
        case .fair: 2
        case .serious: 3
        case .critical: 4
        default: 0
        }
        return HStack(spacing: 3) {
            ForEach(1...4, id: \.self) { step in
                Capsule().fill(step <= level ? tone.tint : .white.opacity(0.1))
            }
        }
    }

    private func trend(_ kind: HomeLayout.Kind) -> [Double] {
        history.map { sample in
            switch kind {
            case .cpu: sample.cpu ?? 0
            case .memory: sample.memory.map { Double($0.used) / Double($0.total) } ?? 0
            default: 0
            }
        }
    }

    private var detail: String? {
        switch kind {
        case .cpu:
            let values = history.compactMap(\.cpu)
            guard !values.isEmpty else { return nil }
            return language.format("平均 %@", NotchStatusView.percent(values.reduce(0, +) / Double(values.count)))
        case .memory:
            return fraction.map { language.format("%@ 已使用", NotchStatusView.percent($0)) }
        case .battery:
            return snapshot?.battery.map { NotchStatusView.powerLabel($0, language: language) }
        case .disk:
            return snapshot?.disk.map { language.format("共 %@", NotchStatusView.diskSpace($0.total)) }
        case .thermal:
            return snapshot.map { _ in language.text("系統散熱狀態") }
        case .network:
            return language.text("即時速率")
        case .music, .codex, .timer, .calendar, .keepAwake:
            return nil
        }
    }

    private var accessibilitySummary: String {
        if kind == .network {
            let rate = snapshot?.network
            let format: (Double?) -> String = { $0.map { NotchStatusView.bytes(UInt64($0.rounded())) + "/s" } ?? "—" }
            return "\(title), \(language.text("下載")) \(format(rate?.download)), \(language.text("上傳")) \(format(rate?.upload))"
        }
        return [title, value, detail].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A minimal line-and-area trend chart.
struct Sparkline: View {
    struct Series {
        let values: [Double]
        let color: Color
    }

    let series: [Series]
    let fixedMaximum: Double?

    var body: some View {
        let maximum = fixedMaximum ?? max(1, series.flatMap(\.values).max() ?? 1)
        GeometryReader { geometry in
            ZStack {
                ForEach(series.indices, id: \.self) { index in
                    let line = series[index]
                    if line.values.count > 1 {
                        area(line.values, maximum: maximum, size: geometry.size)
                            .fill(LinearGradient(colors: [line.color.opacity(0.28), line.color.opacity(0)],
                                                 startPoint: .top, endPoint: .bottom))
                        path(line.values, maximum: maximum, size: geometry.size)
                            .stroke(line.color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    } else {
                        Capsule().fill(.white.opacity(0.08)).frame(height: 1).frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func points(_ values: [Double], maximum: Double, size: CGSize) -> [CGPoint] {
        // Spread the samples across the full width until history fills, then scroll at a fixed pitch.
        let step = size.width / CGFloat(max(1, values.count - 1))
        let offset = size.width - step * CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            CGPoint(x: offset + step * CGFloat(index),
                    y: size.height - 1 - (size.height - 2) * CGFloat(min(max(value / maximum, 0), 1)))
        }
    }

    private func path(_ values: [Double], maximum: Double, size: CGSize) -> Path {
        Path { path in path.addLines(points(values, maximum: maximum, size: size)) }
    }

    private func area(_ values: [Double], maximum: Double, size: CGSize) -> Path {
        let points = points(values, maximum: maximum, size: size)
        return Path { path in
            guard let first = points.first, let last = points.last else { return }
            // addLines would start a new subpath; keep one outline from the baseline through every sample.
            path.move(to: CGPoint(x: first.x, y: size.height))
            points.forEach { path.addLine(to: $0) }
            path.addLine(to: CGPoint(x: last.x, y: size.height))
            path.closeSubpath()
        }
    }
}
