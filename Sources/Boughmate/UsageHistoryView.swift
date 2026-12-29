import SwiftUI

/// Recent weeks of agent use as a calendar of squares, with the figures beside it.
struct UsageHistoryCard: View {
    let summary: UsageHistorySummary
    let language: SettingsLanguage

    // The Command Line Tools SDK has no @State macro, so the wrapper is spelled out.
    private var hoveredCell = State<UsageHistorySummary.Cell?>(initialValue: nil)
    private var hovered: UsageHistorySummary.Cell? { hoveredCell.wrappedValue }

    init(summary: UsageHistorySummary, language: SettingsLanguage) {
        self.summary = summary
        self.language = language
    }

    static let weeks = 17
    static let height: CGFloat = 130
    private static let square: CGFloat = 10
    private static let gap: CGFloat = 2.5

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(language.text("用量紀錄"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer(minLength: 4)
                Text(verbatim: hovered.map(detail) ?? language.format("%@起", date(summary.firstDay)))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.white.opacity(hovered == nil ? 0.6 : 0.85))
            }
            .lineLimit(1)
            .frame(height: 16)
            HStack(alignment: .top, spacing: 18) {
                calendar
                figures
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.1)).allowsHitTesting(false) }
        .help(language.text("輸入與輸出的 token，不含重複讀取的快取。只在這台 Mac 上計算。"))
    }

    private var calendar: some View {
        HStack(spacing: 0) {
            ForEach(summary.weeks.indices, id: \.self) { week in
                VStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { day in
                        square(summary.weeks[week][day])
                    }
                }
            }
        }
        // The gaps belong to the squares' hover areas, so the outer half of the first one is taken back.
        .padding(-Self.gap / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("用量紀錄"))
        .accessibilityValue(accessibilityDays)
    }

    private func square(_ cell: UsageHistorySummary.Cell?) -> some View {
        RoundedRectangle(cornerRadius: 2.5)
            .fill(cell.map(fill) ?? .clear)
            .overlay {
                if let cell, cell == hovered { RoundedRectangle(cornerRadius: 2.5).strokeBorder(.white.opacity(0.9)) }
            }
            .frame(width: Self.square, height: Self.square)
            .padding(Self.gap / 2)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { hoveredCell.wrappedValue = cell } else if hovered == cell { hoveredCell.wrappedValue = nil }
            }
    }

    private func fill(_ cell: UsageHistorySummary.Cell) -> Color {
        cell.level == 0 ? .white.opacity(cell.isBeforeRecord ? 0.03 : 0.1)
            : NotchAIUsageView.tint.opacity([0.3, 0.52, 0.76, 1][cell.level - 1])
    }

    private var figures: some View {
        VStack(spacing: 5) {
            figure("總量", tokens(summary.total))
            figure("連續使用", language.format("%d 天", summary.streak))
            figure("最忙的一天", "\(date(summary.busiest.date)) · \(tokens(summary.busiest.day.total))")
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
            Text(language.text(title))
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
        HStack(spacing: 5) {
            Circle().fill(source.usageTint).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(verbatim: "\(source.fullName) \((Double(value) / Double(summary.total)).formatted(.percent.precision(.fractionLength(0)).locale(language.locale)))")
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Wording

    private func detail(_ cell: UsageHistorySummary.Cell) -> String {
        guard cell.day.total > 0 else {
            let reason = cell.isBeforeRecord ? language.text("沒有紀錄") : language.text("沒有使用")
            return "\(date(cell.date)) · \(reason)"
        }
        let services = [(NotchNotice.Source.claude, cell.day.claude), (.codex, cell.day.codex)]
            .filter { $0.1 > 0 }.map { "\($0.0.fullName) \(tokens($0.1))" }
        return ([date(cell.date)] + services).joined(separator: " · ")
    }

    private var accessibilityDays: String {
        summary.weeks.joined().compactMap { $0 }.filter { $0.day.total > 0 }.suffix(7).map(detail).joined(separator: ", ")
    }

    private func date(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().locale(language.locale))
    }

    private func tokens(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(language.locale))
    }
}
