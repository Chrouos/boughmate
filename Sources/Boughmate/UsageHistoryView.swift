import SwiftUI

/// Recent weeks of agent use as a calendar of squares, with the figures beside it. A click opens the
/// full report.
struct UsageHistoryCard: View {
    let summary: UsageHistorySummary
    let language: SettingsLanguage
    var open: () -> Void = {}

    static let weeks = 17
    static let height: CGFloat = 130
    private var format: UsageHistoryFormat { UsageHistoryFormat(language: language) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        UsageCalendar(summary: summary, language: language, square: 10, tint: NotchAIUsageView.tint, base: .white,
                      beside: { figures }) { hovered in
            HStack(spacing: 8) {
                Text(language.text("用量紀錄"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer(minLength: 4)
                Text(verbatim: hovered.map(format.detail) ?? language.format("%@起", format.date(summary.firstDay)))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.white.opacity(hovered == nil ? 0.6 : 0.85))
            }
            .lineLimit(1)
            .frame(height: 16)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .background(.white.opacity(0.05), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1)).allowsHitTesting(false) }
        .contentShape(shape)
        .hoverHighlight(shape, hover: 0.04, onTop: true)
        .onTapGesture(perform: open)
        .accessibilityAction(named: language.text("打開完整報告"), open)
        .help(language.text("打開完整報告"))
    }

    private var figures: some View {
        VStack(spacing: 5) {
            figure(language.text("總量"), format.tokens(summary.total))
            figure(language.text("連續使用"), language.format("%d 天", summary.streak))
            figure(language.text("最忙的一天"), "\(format.date(summary.busiest.date)) · \(format.tokens(summary.busiest.day.total))")
            HStack(spacing: 10) {
                share(.claude, summary.claude)
                Spacer(minLength: 0)
                share(.codex, summary.codex)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: title)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.65))
            Spacer(minLength: 4)
            Text(verbatim: value)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 16)
        .accessibilityElement(children: .combine)
    }

    private func share(_ source: NotchNotice.Source, _ value: Int) -> some View {
        let percent = (Double(value) / Double(summary.total)).formatted(.percent.precision(.fractionLength(0)).locale(language.locale))
        return HStack(spacing: 5) {
            Circle().fill(source.usageTint).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(verbatim: "\(source.fullName) \(percent)")
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 16)
        .accessibilityElement(children: .combine)
    }
}

/// The squares themselves, under a heading that is told which day the pointer is on.
struct UsageCalendar<Heading: View, Beside: View>: View {
    let summary: UsageHistorySummary
    let language: SettingsLanguage
    let square: CGFloat
    let tint: Color
    let base: Color
    let showsMonths: Bool
    let beside: Beside
    let heading: (UsageHistorySummary.Cell?) -> Heading

    // The Command Line Tools SDK has no @State macro, so the wrapper is spelled out.
    private var hoveredCell = State<UsageHistorySummary.Cell?>(initialValue: nil)
    private var hovered: UsageHistorySummary.Cell? { hoveredCell.wrappedValue }
    private var gap: CGFloat { square / 4 }

    init(summary: UsageHistorySummary, language: SettingsLanguage, square: CGFloat, tint: Color, base: Color,
         showsMonths: Bool = false, @ViewBuilder beside: () -> Beside = { EmptyView() },
         @ViewBuilder heading: @escaping (UsageHistorySummary.Cell?) -> Heading) {
        self.summary = summary
        self.language = language
        self.square = square
        self.tint = tint
        self.base = base
        self.showsMonths = showsMonths
        self.beside = beside()
        self.heading = heading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(hovered)
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    if showsMonths { months }
                    calendar
                }
                beside
            }
        }
    }

    /// Each month's name over the week it begins in, unless the one before leaves no room.
    private var months: some View {
        let starts = summary.weeks.map { $0.compactMap { $0 }.first { Calendar.current.component(.day, from: $0.date) == 1 }?.date }
        return HStack(spacing: 0) {
            ForEach(starts.indices, id: \.self) { week in
                Color.clear
                    .frame(width: square + gap, height: 12)
                    .overlay(alignment: .leading) {
                        if let date = starts[week], week < starts.count - 1 {
                            Text(verbatim: date.formatted(.dateTime.month(.abbreviated).locale(language.locale)))
                                .font(.system(size: 10))
                                .foregroundStyle(base.opacity(0.55))
                                .fixedSize()
                        }
                    }
            }
        }
        .accessibilityHidden(true)
    }

    private var calendar: some View {
        HStack(spacing: 0) {
            ForEach(summary.weeks.indices, id: \.self) { week in
                VStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { day in
                        cell(summary.weeks[week][day])
                    }
                }
            }
        }
        // The gaps belong to the squares' hover areas, so the outer half of the first one is taken back.
        .padding(-gap / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("用量紀錄"))
        .accessibilityValue(summary.weeks.joined().compactMap { $0 }.filter { $0.day.total > 0 }.suffix(7)
            .map(UsageHistoryFormat(language: language).detail).joined(separator: ", "))
    }

    private func cell(_ cell: UsageHistorySummary.Cell?) -> some View {
        RoundedRectangle(cornerRadius: gap)
            .fill(cell.map(fill) ?? .clear)
            .overlay {
                if let cell, cell == hovered { RoundedRectangle(cornerRadius: gap).strokeBorder(base.opacity(0.9)) }
            }
            .frame(width: square, height: square)
            .padding(gap / 2)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { hoveredCell.wrappedValue = cell } else if hovered == cell { hoveredCell.wrappedValue = nil }
            }
    }

    private func fill(_ cell: UsageHistorySummary.Cell) -> Color {
        cell.level == 0 ? base.opacity(cell.isBeforeRecord ? 0.03 : 0.1)
            : tint.opacity([0.3, 0.52, 0.76, 1][cell.level - 1])
    }
}

/// Wording for the token history, shared by the panel and the window.
struct UsageHistoryFormat {
    let language: SettingsLanguage

    func detail(_ cell: UsageHistorySummary.Cell) -> String {
        guard cell.day.total > 0 else {
            let reason = cell.isBeforeRecord ? language.text("沒有紀錄") : language.text("沒有使用")
            return "\(date(cell.date)) · \(reason)"
        }
        let services = [(NotchNotice.Source.claude, cell.day.claude), (.codex, cell.day.codex)]
            .filter { $0.1 > 0 }.map { "\($0.0.fullName) \(tokens($0.1))" }
        return ([date(cell.date)] + services).joined(separator: " · ")
    }

    func date(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().locale(language.locale))
    }

    func day(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().weekday().locale(language.locale))
    }

    func tokens(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(language.locale))
    }
}
