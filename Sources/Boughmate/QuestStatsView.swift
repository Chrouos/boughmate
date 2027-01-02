import SwiftUI

extension TurnTime {
    /// "45 分", "3 小時" or "3 小時 20 分": the whole minutes that have passed.
    static func text(_ seconds: TimeInterval, in language: SettingsLanguage) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return language.text("不到 1 分") }
        if minutes < 60 { return language.format("%@ 分", "\(minutes)") }
        if minutes % 60 == 0 { return language.format("%d 小時", minutes / 60) }
        return language.format("%d 小時 %d 分", minutes / 60, minutes % 60)
    }

    func workText(in language: SettingsLanguage) -> String { Self.text(working, in: language) }

    /// Nil when nobody asked. Where time nobody could divide would change the reading, it says "at least".
    func waitText(in language: SettingsLanguage) -> String? {
        guard waiting + untimed > 0 else { return nil }
        if Int(waiting / 60) == Int((waiting + untimed) / 60) { return Self.text(waiting, in: language) }
        return waiting < 60 ? language.text("時間不明") : language.format("至少 %@", Self.text(waiting, in: language))
    }
}

extension QuestLog.Day {
    /// The day's short name, in the app's language. On a narrow page a single letter has to do.
    func name(in language: SettingsLanguage, calendar: Calendar = .current, isNarrow: Bool = false) -> String {
        var calendar = calendar
        calendar.locale = language.locale
        let names = isNarrow ? calendar.veryShortStandaloneWeekdaySymbols : calendar.shortStandaloneWeekdaySymbols
        return names[(calendar.firstWeekday - 1 + id) % names.count]
    }

    /// Everything about the day, for the pointer and VoiceOver.
    func words(in language: SettingsLanguage, calendar: Calendar = .current) -> String {
        [name(in: language, calendar: calendar), isToday ? language.text("今天") : nil,
         time?.workText(in: language) ?? language.text("沒有紀錄"),
         time?.waitText(in: language).map { language.text("等你批准") + " " + $0 }]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// What the week's finished turns took: the agents' work, their waiting for approval, and the work day by
/// day. On a narrow page the chart goes first and the waiting next; a reading is never cut short.
struct QuestStatsView: View {
    static let height: CGFloat = 50
    private static let barHeight: CGFloat = 20

    let week: QuestLog.Week
    let time: TurnTime
    let isLast: Bool
    let now: Date
    let language: SettingsLanguage

    private var title: String { language.text(isLast ? "上週 Agent 工作時間" : "本週 Agent 工作時間") }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row { chart(column: 26) }
            row { chart(column: 15, isNarrow: true) }
            HStack(spacing: 14) { figures }
            work
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height - 6)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
        .frame(height: Self.height, alignment: .top)
    }

    private func row(@ViewBuilder _ chart: () -> some View) -> some View {
        HStack(spacing: 14) {
            figures
            Spacer(minLength: 0)
            chart()
        }
    }

    @ViewBuilder
    private var figures: some View {
        work
        if let wait = time.waitText(in: language) {
            figure(language.text("等你批准"), wait,
                   help: language.text("請求在瀏海等你回答的時間，同一個工作階段同時有好幾個只算一次。在 Agent 自己的視窗回答時看不出是何時回答的，所以不算。"))
        }
    }

    private var work: some View {
        figure(title, time.workText(in: language),
               help: language.text("做完的每一輪加起來，同時工作的 Agent 各算各的。等待批准和 Mac 睡眠的時間不算。"))
    }

    private func figure(_ label: String, _ value: String, help: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: label).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
            Text(verbatim: value).font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .lineLimit(1)
        .fixedSize()
        .contentShape(Rectangle())
        .help(help)
        .accessibilityElement()
        .accessibilityLabel(label + " · " + value)
        .accessibilityHint(help)
    }

    private func chart(column: CGFloat, isNarrow: Bool = false) -> some View {
        let days = week.chart(at: now), most = days.compactMap(\.time?.working).max() ?? 0
        return HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 2) {
                    bar(day, share: most > 0 ? (day.time?.working ?? 0) / most : 0)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.barHeight, alignment: .bottom)
                        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.25)).frame(height: 1) }
                    Text(verbatim: day.name(in: language, isNarrow: isNarrow))
                        .font(.system(size: 10, weight: day.isToday ? .bold : .regular))
                        .foregroundStyle(.white.opacity(day.isToday ? 1 : 0.75))
                        .fixedSize()
                        .padding(.horizontal, isNarrow ? 2 : 3)
                        .background(.white.opacity(day.isToday ? 0.22 : 0), in: Capsule())
                }
                .frame(minWidth: column, idealWidth: column, maxWidth: 2 * column)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .help(day.words(in: language))
                .accessibilityElement()
                .accessibilityLabel(day.words(in: language))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    /// From zero, so twice the height is twice the time. The least of them still leaves a mark, and a day
    /// without any leaves none.
    private func bar(_ day: QuestLog.Day, share: Double) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
            .fill(NotchQuestView.tint)
            .frame(width: 11, height: day.time == nil ? 0 : max(2, Self.barHeight * share))
    }
}
