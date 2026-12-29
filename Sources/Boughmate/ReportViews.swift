import Charts
import SwiftUI

/// The daily totals over a stretch of time, for the window's usage report.
struct UsageReport: Equatable {
    enum Period: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90, all = 0
        var id: Self { self }
        var title: String {
            switch self {
            case .week: "7 天"
            case .month: "30 天"
            case .quarter: "90 天"
            case .all: "全部"
            }
        }
    }

    enum Service: String, CaseIterable, Identifiable {
        case all, claude, codex
        var id: Self { self }
        func shows(_ source: NotchNotice.Source) -> Bool { self == .all || rawValue == source.rawValue }
    }

    struct Bar: Equatable, Identifiable {
        let start: Date
        let source: NotchNotice.Source
        let tokens: Int
        var id: String { "\(start.timeIntervalSince1970) \(source.rawValue)" }
    }

    struct Row: Equatable, Identifiable {
        let date: Date
        let claude: Int
        let codex: Int
        var id: Date { date }
        var total: Int { claude + codex }
    }

    /// Used days, the latest first.
    let rows: [Row]
    /// One pair per day, or per week over a long stretch.
    let bars: [Bar]
    let isWeekly: Bool
    let range: ClosedRange<Date>
    let dayCount: Int
    var total: Int { rows.reduce(0) { $0 + $1.total } }
    var busiest: Row? { rows.max { ($0.total, $0.date) < ($1.total, $1.date) } }
    var dailyAverage: Int { dayCount > 0 ? total / dayCount : 0 }

    init(days: [String: UsageHistory.Day], period: Period, service: Service, now: Date,
         calendar: Calendar = UsageHistory.dayCalendar()) {
        let today = calendar.startOfDay(for: now)
        let used = days.compactMap { key, day -> Row? in
            guard let date = UsageHistory.date(key, calendar: calendar), date <= today else { return nil }
            return Row(date: date, claude: service.shows(.claude) ? day.claude : 0, codex: service.shows(.codex) ? day.codex : 0)
        }.filter { $0.total > 0 }.sorted { $0.date > $1.date }
        let first = period == .all ? used.last?.date ?? today
            : calendar.date(byAdding: .day, value: 1 - period.rawValue, to: today)!
        rows = used.filter { $0.date >= first }
        dayCount = (calendar.dateComponents([.day], from: first, to: today).day ?? 0) + 1
        let weekly = dayCount > 92
        isWeekly = weekly
        let unit: Calendar.Component = weekly ? .weekOfYear : .day
        func start(_ date: Date) -> Date { calendar.dateInterval(of: unit, for: date)?.start ?? date }
        let groups = Dictionary(grouping: rows) { start($0.date) }
        bars = groups.keys.sorted().flatMap { key in
            [Bar(start: key, source: .claude, tokens: groups[key]!.reduce(0) { $0 + $1.claude }),
             Bar(start: key, source: .codex, tokens: groups[key]!.reduce(0) { $0 + $1.codex })].filter { $0.tokens > 0 }
        }
        range = start(first)...calendar.date(byAdding: unit, value: 1, to: start(today))!
    }

    func tokens(_ source: NotchNotice.Source) -> Int { rows.reduce(0) { $0 + (source == .claude ? $1.claude : $1.codex) } }
}

extension NotchNotice.Source {
    /// The service's colour in the window, which follows the system's light or dark look. The panel's
    /// own tints are too pale on white.
    var reportColor: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return switch (self, isDark) {
            case (.claude, false): NSColor(srgbRed: 0xD2 / 255, green: 0x60 / 255, blue: 0x2A / 255, alpha: 1)
            case (.claude, true): NSColor(srgbRed: 0xD9 / 255, green: 0x65 / 255, blue: 0x2F / 255, alpha: 1)
            case (.codex, false): NSColor(srgbRed: 0x1F / 255, green: 0x9D / 255, blue: 0x6B / 255, alpha: 1)
            case (.codex, true): NSColor(srgbRed: 0x1F / 255, green: 0xA6 / 255, blue: 0x73 / 255, alpha: 1)
            }
        })
    }
}

// MARK: Shared pieces

/// A report's title over its cards.
private struct ReportPage<Content: View, Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(verbatim: title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    accessory
                }
                content
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ReportCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(verbatim: title).font(.headline) }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ReportFigure: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title).font(.subheadline).foregroundStyle(.secondary)
            Text(verbatim: value).font(.system(size: 26, weight: .light).monospacedDigit()).minimumScaleFactor(0.6)
            Text(verbatim: detail ?? " ").font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private let figureColumns = [GridItem(.adaptive(minimum: 140), spacing: 12)]

private struct ServiceDot: View {
    let source: NotchNotice.Source
    var body: some View { Circle().fill(source.reportColor).frame(width: 8, height: 8).accessibilityHidden(true) }
}

/// Offers to switch the history on, where a report has nothing without it.
private struct UsageHistoryOff: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        let language = controller.settingsLanguage
        ReportCard {
            Text(verbatim: language.text("每日用量已關閉。"))
            Button(language.text("開啟每日用量")) {
                controller.usageHistoryEnabled = true
                Task { await controller.refreshUsageHistory() }
            }
        }
    }
}

// MARK: Overview

struct OverviewReport: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        let now = Date.now
        let format = UsageHistoryFormat(language: language)
        let week = UsageReport(days: controller.usageHistoryDays, period: .week, service: .all, now: now)
        let today = week.rows.first { Calendar.current.isDate($0.date, inSameDayAs: now) }
        let log = controller.questLog.shown(at: now)
        ReportPage(title: language.text("總覽")) {
            EmptyView()
        } content: {
            LazyVGrid(columns: figureColumns, spacing: 12) {
                if controller.usageHistoryEnabled {
                    ReportFigure(title: language.text("今天"), value: format.tokens(today?.total ?? 0), detail: "token")
                    ReportFigure(title: language.text("最近 7 天"), value: format.tokens(week.total), detail: "token")
                    ReportFigure(title: language.text("連續使用"),
                                 value: language.format("%d 天", controller.usageHistorySummary?.streak ?? 0))
                }
                ReportFigure(title: language.text(log?.isLast == true ? "上週助理工作時間" : "本週助理工作時間"),
                             value: log?.week.time?.workText(in: language) ?? "—",
                             detail: log.map { language.format("完成 %d 輪", $0.week.wins) })
            }
            quotas(now: now)
            if !controller.usageHistoryEnabled {
                UsageHistoryOff(controller: controller)
            } else if let summary = controller.usageHistorySummary {
                ReportCard(title: language.text("每日用量")) {
                    UsageCalendar(summary: summary, language: language, square: 13, tint: NotchNotice.Source.codex.reportColor,
                                  base: .primary) { cell in
                        Text(verbatim: cell.map(format.detail) ?? language.format("%@起", format.date(summary.firstDay)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func quotas(now: Date) -> some View {
        let services: [(NotchNotice.Source, [AIUsageWindow], Date?)] = [
            (.codex, controller.codexSnapshot?.windows ?? [], controller.codexUsageUpdatedAt),
            (.claude, controller.claudeUsage?.windows ?? [], controller.claudeUsage?.updatedAt)
        ]
        let format = CodexUsageFormat(language: language)
        return ReportCard(title: language.text("剩餘額度")) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                ForEach(services, id: \.0) { source, windows, updatedAt in
                    if windows.isEmpty {
                        GridRow {
                            Text(verbatim: source.fullName)
                            Text(verbatim: language.text("目前無額度資料")).foregroundStyle(.secondary).gridCellColumns(4)
                        }
                    }
                    ForEach(windows.indices, id: \.self) { index in
                        let window = windows[index], isExpired = window.isExpired(at: now)
                        let tone: StatusTone = isExpired ? .unavailable : .codex(window.usedPercent)
                        GridRow {
                            Text(verbatim: index == 0 ? source.fullName : "")
                            Text(verbatim: format.shortTitle(window)).foregroundStyle(.secondary)
                            ProgressView(value: format.remaining(window), total: 100)
                                .tint(tone.isAlert ? tone.tint : source.reportColor)
                                .accessibilityHidden(true)
                            Text(verbatim: format.percent(format.remaining(window))).monospacedDigit().gridColumnAlignment(.trailing)
                            Text(verbatim: isExpired ? language.text("讀值已過期") : format.reset(window, now: now) ?? "")
                                .foregroundStyle(.secondary)
                                .help(updatedAt.map { language.format("上次更新 %@", format.relative($0, now: now)) } ?? "")
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .lineLimit(1)
        }
    }
}

// MARK: AI usage

struct UsageReportView: View {
    @ObservedObject var controller: NotchController
    private var period = State<UsageReport.Period>(initialValue: .month)
    private var service = State<UsageReport.Service>(initialValue: .all)
    private var selected = State<Date?>(initialValue: nil)

    init(controller: NotchController) { self.controller = controller }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var format: UsageHistoryFormat { UsageHistoryFormat(language: language) }

    var body: some View {
        let report = UsageReport(days: controller.usageHistoryDays, period: period.wrappedValue,
                                 service: service.wrappedValue, now: .now)
        ReportPage(title: language.text("AI 用量")) {
            if controller.usageHistoryEnabled {
                Button { Task { await controller.refreshUsageHistory() } } label: { Image(systemName: "arrow.clockwise") }
                    .help(language.text("重新讀取用量"))
                    .accessibilityLabel(language.text("重新讀取用量"))
            }
        } content: {
            if !controller.usageHistoryEnabled {
                UsageHistoryOff(controller: controller)
            } else {
                HStack(spacing: 12) {
                    Picker(language.text("期間"), selection: period.projectedValue) {
                        ForEach(UsageReport.Period.allCases) { Text(verbatim: language.text($0.title)).tag($0) }
                    }
                    .fixedSize()
                    Picker(language.text("服務"), selection: service.projectedValue) {
                        Text(verbatim: language.text("全部")).tag(UsageReport.Service.all)
                        Text(verbatim: "Claude Code").tag(UsageReport.Service.claude)
                        Text(verbatim: "Codex").tag(UsageReport.Service.codex)
                    }
                    .fixedSize()
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                LazyVGrid(columns: figureColumns, spacing: 12) {
                    ReportFigure(title: language.text("總量"), value: format.tokens(report.total), detail: "token")
                    ReportFigure(title: language.text("每天平均"), value: format.tokens(report.dailyAverage), detail: "token")
                    ReportFigure(title: language.text("最忙的一天"), value: report.busiest.map { format.tokens($0.total) } ?? "—",
                                 detail: report.busiest.map { format.date($0.date) })
                    ReportFigure(title: language.text("使用天數"), value: language.format("%d 天", report.rows.count),
                                 detail: language.format("共 %d 天", report.dayCount))
                }
                ReportCard(title: language.text(report.isWeekly ? "每週用量" : "每日用量")) { chart(report) }
                if !report.rows.isEmpty { ReportCard(title: language.text("明細")) { table(report) } }
                Text(verbatim: language.text("輸入與輸出的 token，不含重複讀取的快取。只在這台 Mac 上計算。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chart(_ report: UsageReport) -> some View {
        let unit: Calendar.Component = report.isWeekly ? .weekOfYear : .day
        let calendar = UsageHistory.dayCalendar()
        let picked = selected.wrappedValue.flatMap { date in
            report.bars.filter { calendar.isDate($0.start, equalTo: date, toGranularity: unit) }.nilIfNone
        }
        return VStack(alignment: .leading, spacing: 8) {
            // The legend doubles as the reading under the pointer, so nothing covers the bars.
            HStack(spacing: 14) {
                ForEach([NotchNotice.Source.claude, .codex].filter(service.wrappedValue.shows), id: \.self) { source in
                    let tokens = picked.map { $0.filter { $0.source == source }.reduce(0) { $0 + $1.tokens } } ?? report.tokens(source)
                    HStack(spacing: 5) {
                        ServiceDot(source: source)
                        Text(verbatim: "\(source.fullName) \(format.tokens(tokens))")
                    }
                }
                Spacer()
                if let start = picked?.first?.start { Text(verbatim: format.date(start)) }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            if report.bars.isEmpty {
                Text(verbatim: language.text("這段期間沒有使用。"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                Chart(report.bars) { bar in
                    BarMark(x: .value("day", bar.start, unit: unit, calendar: calendar), y: .value("tokens", bar.tokens),
                            width: .ratio(0.72))
                        .foregroundStyle(bar.source.reportColor)
                        .opacity(picked == nil || picked!.contains(bar) ? 1 : 0.4)
                        .cornerRadius(2)
                        .accessibilityLabel(format.date(bar.start))
                        .accessibilityValue("\(bar.source.fullName) \(format.tokens(bar.tokens))")
                }
                .chartXScale(domain: report.range)
                .chartXSelection(value: selected.projectedValue)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(.quaternary)
                        AxisValueLabel { if let tokens = value.as(Int.self) { Text(verbatim: format.tokens(tokens)) } }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 7)) { value in
                        AxisValueLabel { if let date = value.as(Date.self) { Text(verbatim: format.date(date)) } }
                    }
                }
                .frame(height: 200)
            }
        }
    }

    private func table(_ report: UsageReport) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 7) {
            GridRow {
                Text(verbatim: language.text("日期")).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "Claude Code")
                Text(verbatim: "Codex")
                Text(verbatim: language.text("合計"))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ForEach(report.rows) { row in
                Divider()
                GridRow {
                    Text(verbatim: format.day(row.date)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: row.claude > 0 ? format.tokens(row.claude) : "—")
                    Text(verbatim: row.codex > 0 ? format.tokens(row.codex) : "—")
                    Text(verbatim: format.tokens(row.total)).fontWeight(.medium)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Agents

struct AgentReportView: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        ReportPage(title: language.text("助理工作")) {
            EmptyView()
        } content: {
            if let (week, isLast) = controller.questLog.shown() {
                figures(week, isLast: isLast)
                ReportCard(title: language.text("每天的工作時間")) { chart(week) }
                ReportCard(title: language.text("專案")) { projects(week) }
            } else {
                ReportCard {
                    Text(verbatim: language.text("這兩週還沒有紀錄。助理做完一輪工作後，這裡會列出工作時間和專案。"))
                    if !controller.codexNoticesEnabled, !controller.claudeNoticesEnabled {
                        Button(language.text("連接助理")) { controller.settingsCategory = .aiUsage }
                    }
                }
            }
        }
    }

    private func figures(_ week: QuestLog.Week, isLast: Bool) -> some View {
        LazyVGrid(columns: figureColumns, spacing: 12) {
            ReportFigure(title: language.text(isLast ? "上週助理工作時間" : "本週助理工作時間"),
                         value: week.time?.workText(in: language) ?? "—")
            ReportFigure(title: language.text("等你批准"), value: week.time?.waitText(in: language) ?? "—")
            ReportFigure(title: language.text("完成輪數"), value: week.wins.formatted(.number.locale(language.locale)))
            ReportFigure(title: language.text("專案"), value: week.projects.count.formatted(.number.locale(language.locale)))
        }
    }

    private func chart(_ week: QuestLog.Week) -> some View {
        let days = week.chart()
        return Chart(days) { day in
            BarMark(x: .value("day", day.name(in: language)), y: .value("hours", (day.time?.working ?? 0) / 3600), width: .ratio(0.5))
                .foregroundStyle(Color.accentColor)
                .cornerRadius(3)
                .annotation(position: .top) {
                    if let time = day.time { Text(verbatim: time.workText(in: language)).font(.caption2).foregroundStyle(.secondary) }
                }
                .accessibilityLabel(day.words(in: language))
        }
        .chartXScale(domain: days.map { $0.name(in: language) })
        .chartYAxis(.hidden)
        .frame(height: 150)
    }

    private func projects(_ week: QuestLog.Week) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 7) {
            GridRow {
                Text(verbatim: language.text("專案")).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: language.text("等級"))
                Text(verbatim: language.text("完成輪數"))
                Text(verbatim: language.text("工作時間"))
                Text(verbatim: language.text("等你批准"))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ForEach(week.ranked, id: \.name) { name, entry in
                Divider()
                GridRow {
                    Text(verbatim: name).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: entry.from < entry.level ? "Lv.\(entry.from) → \(entry.level)" : "Lv.\(entry.level)")
                    Text(verbatim: "\(entry.wins)")
                    Text(verbatim: entry.time?.workText(in: language) ?? "—")
                    Text(verbatim: entry.time?.waitText(in: language) ?? "—")
                }
                .lineLimit(1)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private extension Array {
    var nilIfNone: Self? { isEmpty ? nil : self }
}
