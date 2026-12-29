import SwiftUI

struct NotchAIUsageView: View {
    @ObservedObject var controller: NotchController

    /// Two services side by side do not fit the panel width, so each card stacks its readings
    /// below the name; this height shows both cards without scrolling.
    static let contentHeight: CGFloat = 230

    /// The pace line under a gauge, which makes its service's card taller.
    static let paceLineHeight: CGFloat = 14

    /// The page grows by each service's pace line, so neither card scrolls out of view.
    static func contentHeight(paceCards: Int, shortCards: Int = 0, showsHistory: Bool = false) -> CGFloat {
        contentHeight + CGFloat(paceCards) * paceLineHeight - CGFloat(shortCards) * shortCardSaving
            + (showsHistory ? UsageHistoryCard.height + 10 : 0)
    }

    /// What a card saves when its only reading sits beside the name instead of below it.
    private static let shortCardSaving: CGFloat = 40

    /// How many cards have a single reading. One with a pace line keeps the full height, since the
    /// longer line may not fit beside the name.
    static func shortCards(_ services: [[AIUsageWindow]], paceCards: Int) -> Int {
        max(0, services.filter { $0.count == 1 }.count - paceCards)
    }

    /// How many service cards show a pace line at `now`: those with a live reading whose pace
    /// runs out before the reset.
    static func paceCards(codex: [AIUsageWindow], codexReadAt: Date?, claude: ClaudeUsage.Snapshot?, now: Date) -> Int {
        func paces(_ windows: [AIUsageWindow], readAt: Date?, dropsExpired: Bool) -> Bool {
            guard let readAt else { return false }
            return windows.contains { !(dropsExpired && $0.isExpired(at: now)) && $0.runsOut(readAt: readAt) != nil }
        }
        return (paces(codex, readAt: codexReadAt, dropsExpired: false) ? 1 : 0) +
            (paces(claude?.windows ?? [], readAt: claude?.updatedAt, dropsExpired: true) ? 1 : 0)
    }
    static let tint = Color(red: 0.57, green: 0.88, blue: 0.75)
    static let claudeTint = Color(red: 1, green: 0.66, blue: 0.48)

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var format: CodexUsageFormat { CodexUsageFormat(language: language) }
    private var snapshot: CodexUsage.Snapshot? { controller.codexSnapshot }

    var body: some View {
        ScrollView {
            rows
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .task(id: controller.visibleCodexRefreshInterval) {
            if controller.visibleCodexRefreshInterval != nil { await controller.monitorCodexUsage() }
        }
        .task { controller.reloadClaudeUsage() }
        // Once each time the page comes into sight, never on a timer.
        .task(id: controller.readsUsageHistory) {
            if controller.readsUsageHistory { await controller.refreshUsageHistory() }
        }
    }

    /// The page's cards without the scroll view, so previews can render them.
    var rows: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 10) {
                codexRow(now: context.date)
                claudeRow(now: context.date)
                if let summary = controller.usageHistorySummary {
                    UsageHistoryCard(summary: summary, language: language) { controller.showReport(.usageReport) }
                }
            }
        }
    }

    // MARK: Rows

    /// One row per service: who it is on the left, its usage windows on the right. When the
    /// readings do not fit beside the name, they wrap below it inside the same card.
    private func codexRow(now: Date) -> some View {
        let windows = snapshot?.windows ?? []
        let identity = identity(.codex, badge: snapshot?.account?.planType.map(format.plan),
                                subtitle: codexSubtitle(now: now), help: snapshot.map(accountLabel))
        return serviceCard(windows: windows, now: now, marksExpiredReadings: false) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    identity
                    Spacer(minLength: 4)
                    codexReadings(windows, now: now)
                    refreshButton(now: now)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        identity
                        Spacer(minLength: 4)
                        refreshButton(now: now)
                    }
                    codexReadings(windows, now: now)
                }
            }
        }
    }

    @ViewBuilder
    private func codexReadings(_ windows: [AIUsageWindow], now: Date) -> some View {
        if windows.isEmpty {
            statusMessage
        } else {
            gauges(windows, now: now, readAt: controller.codexUsageUpdatedAt, marksExpiredReadings: false)
        }
    }

    private func claudeRow(now: Date) -> some View {
        let snapshot = controller.claudeUsage
        let windows = snapshot?.windows ?? []
        let identity = identity(.claude, badge: nil, subtitle: snapshot.map { updated($0.updatedAt, now: now) },
                                help: snapshot.map { format.date($0.updatedAt) })
        return serviceCard(windows: windows, now: now, marksExpiredReadings: true) {
            if windows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    // The way out sits where the other row has its refresh button, so the card keeps its height.
                    HStack(spacing: 12) {
                        identity
                        Spacer(minLength: 4)
                        settingsButton
                    }
                    Text(language.text("設定 Claude Code 的 statusLine 後，完成一輪對話以取得額度。"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        identity
                        Spacer(minLength: 4)
                        gauges(windows, now: now, readAt: snapshot?.updatedAt, marksExpiredReadings: true)
                        reportMark
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            identity
                            Spacer(minLength: 4)
                            reportMark
                        }
                        gauges(windows, now: now, readAt: snapshot?.updatedAt, marksExpiredReadings: true)
                    }
                }
            }
        }
    }

    // MARK: Pieces

    private func identity(_ source: NotchNotice.Source, badge: String?,
                          subtitle: String?, help: String?) -> some View {
        let tint = source.usageTint
        return HStack(spacing: 10) {
            Image(systemName: source.usageIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: source.fullName)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    if let badge {
                        Text(verbatim: badge)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(tint)
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .frame(height: 16)
                            .background(tint.opacity(0.14), in: Capsule())
                            .help(language.text("ChatGPT 方案"))
                            .accessibilityLabel(language.format("ChatGPT 方案：%@", badge))
                    }
                }
                if let subtitle {
                    Text(verbatim: subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.6))
                        .truncationMode(.middle)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .help(help ?? "")
        .accessibilityElement(children: .combine)
        .accessibilityValue(help ?? "")
    }

    /// One quota keeps its ring beside the name. Several line up as rows, so they compare at a glance.
    @ViewBuilder
    private func gauges(_ windows: [AIUsageWindow], now: Date, readAt: Date?, marksExpiredReadings: Bool) -> some View {
        if windows.count > 1 {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(windows.indices, id: \.self) { index in
                    let window = windows[index]
                    row(window, now: now, isExpired: marksExpiredReadings && window.isExpired(at: now), readAt: readAt)
                }
            }
            .frame(minWidth: Self.rowsWidth, maxWidth: .infinity)
        } else if let window = windows.first {
            gauge(window, now: now, isExpired: marksExpiredReadings && window.isExpired(at: now), readAt: readAt)
        }
    }

    /// Wide enough that the rows always go under the name, whatever the language.
    private static let rowsWidth: CGFloat = 340

    private func row(_ window: AIUsageWindow, now: Date, isExpired: Bool, readAt: Date?) -> some View {
        let tone: StatusTone = isExpired ? .unavailable : .codex(window.usedPercent)
        let remaining = format.remaining(window)
        let reset = isExpired ? language.text("讀值已過期") : format.reset(window, now: now)
        let rate = isExpired ? nil : readAt.flatMap(window.pace(readAt:)).map(format.rate)
        let pace = isExpired ? nil : readAt.flatMap(window.runsOut(readAt:)).map { format.pace(runsOut: $0, now: now) }
        return VStack(alignment: .leading, spacing: 1) {
            // Fixed columns, so the rows of both services line up with each other.
            HStack(spacing: 10) {
                Text(verbatim: format.shortTitle(window))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .frame(width: 44, alignment: .leading)
                Capsule()
                    .fill(.white.opacity(0.12))
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule().fill(tone.tint).frame(width: geometry.size.width * remaining / 100)
                        }
                    }
                    .frame(height: 5)
                Text(verbatim: format.percent(remaining))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .frame(width: 38, alignment: .trailing)
                Text(verbatim: reset ?? "")
                    .foregroundStyle(.white.opacity(0.65))
                    .help(format.resetDate(window) ?? "")
                    .frame(width: 92, alignment: .leading)
                Text(verbatim: rate ?? "")
                    .foregroundStyle(.white.opacity(0.65))
                    .help(language.text("這段期間到目前為止的平均使用速度"))
                    .frame(width: 72, alignment: .trailing)
            }
            .font(.system(size: 10.5).monospacedDigit())
            .minimumScaleFactor(0.8)
            if let pace {
                Text(verbatim: pace)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(StatusTone.warning.tint)
                    .help(language.text("照這段期間到目前為止的平均使用速度估算"))
                    .padding(.leading, 54)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(format.accessibilitySummary(window, detail: [reset, rate, pace].compactMap { $0 }.nilIfEmpty?.joined(separator: ", ")))
    }

    private func gauge(_ window: AIUsageWindow, now: Date, isExpired: Bool, readAt: Date?) -> some View {
        let pace = isExpired ? nil : readAt.flatMap(window.runsOut(readAt:)).map { format.pace(runsOut: $0, now: now) }
        let tone: StatusTone = isExpired ? .unavailable : .codex(window.usedPercent)
        let remaining = format.remaining(window)
        let reset = isExpired ? language.text("讀值已過期") : format.reset(window, now: now)
        return HStack(spacing: 8) {
            // Like the battery, the ring and its number show what is left; the line beside it says how much is used.
            CodexUsageRing(fraction: remaining / 100, tint: tone.tint, lineWidth: 4) {
                Text(verbatim: format.percent(remaining))
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                // Short titles ("每週", "5 小時") let two windows share the row beside the name.
                Text(verbatim: format.shortTitle(window))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                Text(verbatim: language.format("已使用 %@", format.percent(window.usedPercent)))
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.72))
                if let reset {
                    Text(verbatim: reset)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .help(format.resetDate(window) ?? "")
                }
                // Only when the pace so far would empty the quota before it resets.
                if let pace {
                    Text(verbatim: pace)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(StatusTone.warning.tint)
                        .help(language.text("照這段期間到目前為止的平均使用速度估算"))
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(format.accessibilitySummary(window, detail: [reset, pace].compactMap { $0 }.nilIfEmpty?.joined(separator: ", ")))
    }

    /// The card takes the tone of its most used live window, so a near-empty quota tints the whole row.
    private func serviceCard<Content: View>(windows: [AIUsageWindow], now: Date, marksExpiredReadings: Bool,
                                            @ViewBuilder content: () -> Content) -> some View {
        let live = windows.filter { !(marksExpiredReadings && $0.isExpired(at: now)) }
        let tone: StatusTone? = live.map(\.usedPercent).max().map { StatusTone.codex($0) }
        let shape = RoundedRectangle(cornerRadius: 14)
        return content()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(tone?.cardFill ?? .white.opacity(0.05), in: shape)
            .overlay { shape.strokeBorder(tone?.cardBorder ?? .white.opacity(0.1)).allowsHitTesting(false) }
    }

    /// Claude Code cannot be queried; it reports after each reply. This mark takes the refresh
    /// button's place so both rows line up, and says why there is nothing to press.
    private var reportMark: some View {
        Image(systemName: "dot.radiowaves.up.forward")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))
            .frame(width: 26, height: 26)
            .background(.white.opacity(0.04), in: Circle())
            .help(language.text("Claude Code 每次回覆後會自動回報額度，無法手動更新。"))
            .accessibilityElement()
            .accessibilityLabel(language.text("Claude Code 每次回覆後會自動回報額度，無法手動更新。"))
    }

    /// Opens Settings on AI Usage, where the status line is set up in one click.
    private var settingsButton: some View {
        Button {
            controller.settingsCategory = .aiUsage
            controller.showSettings()
        } label: {
            Label(language.text("前往設定"), systemImage: "gearshape")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Self.claudeTint)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .hoverHighlight(Capsule(), tint: Self.claudeTint, resting: 0.14, hover: 0.12)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(language.text("在設定中設定 Claude Code 的狀態列"))
    }

    private func refreshButton(now: Date) -> some View {
        Button {
            Task { await controller.refreshCodexUsage() }
        } label: {
            Group {
                if controller.isRefreshingCodexUsage {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(width: 26, height: 26)
            .hoverHighlight(Circle(), resting: 0.08)
        }
        .buttonStyle(.plain)
        .disabled(controller.isRefreshingCodexUsage)
        .help(refreshHelp(now: now))
        .accessibilityLabel(language.text("查詢 Codex 額度"))
        .accessibilityValue(refreshHelp(now: now))
    }

    private var statusMessage: some View {
        let isProblem = switch controller.codexUsage {
        case .executableNotFound, .unavailable: !controller.isRefreshingCodexUsage
        default: false
        }
        return HStack(spacing: 8) {
            Group {
                if controller.isRefreshingCodexUsage {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: isProblem ? "exclamationmark.triangle" : "chart.bar.xaxis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isProblem ? StatusTone.warning.tint : .white.opacity(0.6))
                }
            }
            .accessibilityHidden(true)
            Text(statusLabel)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Both services share the same second line, the time of their last reading; account
    /// problems replace it because they explain why there is no reading.
    private func codexSubtitle(now: Date) -> String? {
        if let snapshot, !snapshot.accountAvailable || snapshot.account == nil { return accountLabel(snapshot) }
        guard let updatedAt = controller.codexUsageUpdatedAt else { return nil }
        return controller.codexUsageRefreshFailed
            ? (now.timeIntervalSince(updatedAt) < 60 ? language.text("更新失敗 · 顯示剛才的資料")
                : language.format("更新失敗 · 顯示 %@ 的資料", format.relative(updatedAt, now: now)))
            : updated(updatedAt, now: now)
    }

    private func updated(_ date: Date, now: Date) -> String {
        // "Updated now" reads oddly; within the first minute say it was just updated.
        now.timeIntervalSince(date) < 60 ? language.text("剛剛更新") : language.format("上次更新 %@", format.relative(date, now: now))
    }

    private var statusLabel: String {
        if controller.isRefreshingCodexUsage { return language.text("正在查詢 Codex 額度…") }
        return switch controller.codexUsage {
        case .idle: language.text("查詢 Codex 額度")
        case .executableNotFound: language.text("找不到 Codex CLI。")
        case .unavailable: language.text("無法取得 Codex 額度，請確認 Codex 已登入 ChatGPT。")
        case .loaded: language.text("目前無額度資料")
        }
    }

    private func refreshHelp(now: Date) -> String {
        guard let updated = controller.codexUsageUpdatedAt else { return language.text("查詢 Codex 額度") }
        return self.updated(updated, now: now)
    }

    private func accountLabel(_ snapshot: CodexUsage.Snapshot) -> String {
        guard snapshot.accountAvailable else { return language.text("無法取得帳號資訊") }
        guard let account = snapshot.account else { return language.text("Codex 尚未登入") }
        if let email = account.email, !email.isEmpty { return email }
        switch account.type {
        case "chatgpt": return language.text("ChatGPT 帳號未提供電子郵件")
        case "apiKey": return "API Key"
        case "amazonBedrock": return "Amazon Bedrock"
        default: return language.text("無法取得帳號資訊")
        }
    }
}

/// A circular gauge shared by the AI Usage page and the home card.
struct CodexUsageRing<Label: View>: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 4
    @ViewBuilder var label: Label

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            label.padding(lineWidth + 2)
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// Wording for Codex usage windows, shared by the page and the home card.
struct CodexUsageFormat {
    let language: SettingsLanguage

    func title(_ window: AIUsageWindow) -> String {
        switch window.windowDurationMins {
        case 300: language.text("5 小時額度")
        case 10_080: language.text("每週額度")
        case let minutes? where minutes > 0: duration(minutes)
        default: language.text("使用額度")
        }
    }

    func shortTitle(_ window: AIUsageWindow) -> String {
        switch window.windowDurationMins {
        case 300: language.text("5 小時")
        case 10_080: language.text("每週")
        case let minutes? where minutes > 0: duration(minutes)
        default: language.text("用量")
        }
    }

    /// What is left of a window, the figure every usage view leads with.
    func remaining(_ window: AIUsageWindow) -> Double {
        min(100, max(0, 100 - window.usedPercent))
    }

    func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0)).locale(language.locale))
    }

    func plan(_ raw: String) -> String {
        switch raw.lowercased() {
        case "prolite", "pro_lite": "Pro Lite"
        default: raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    func reset(_ window: AIUsageWindow, now: Date) -> String? {
        guard let reset = window.resetsAt, reset > 0 else { return nil }
        let relative = relative(Date(timeIntervalSince1970: reset), now: now)
        return language.format("%@重設", relative)
    }

    /// "照目前速度約 1 小時 10 分後用完", or that it may already be used up.
    func pace(runsOut: Date, now: Date) -> String {
        let minutes = Int(runsOut.timeIntervalSince(now) / 60)
        guard minutes >= 1 else { return language.text("照目前速度可能已用完") }
        let span: String
        if minutes < 60 {
            span = language.format("%d 分鐘", minutes)
        } else if minutes < 24 * 60 {
            span = language.format("%d 小時 %d 分", minutes / 60, minutes % 60)
        } else {
            span = language.format("%d 天 %d 小時", minutes / (24 * 60), minutes % (24 * 60) / 60)
        }
        return language.format("照目前速度約 %@後用完", span)
    }

    /// "每小時 6%" or, for a window longer than a day, "每天 11%".
    func rate(_ pace: (percent: Double, isDaily: Bool)) -> String {
        let percent = (pace.percent / 100).formatted(.percent.precision(.fractionLength(pace.percent < 1 ? 1 : 0)).locale(language.locale))
        return pace.isDaily ? language.format("每天 %@", percent) : language.format("每小時 %@", percent)
    }

    func resetDate(_ window: AIUsageWindow) -> String? {
        guard let reset = window.resetsAt, reset > 0 else { return nil }
        return language.format("重設時間 %@", date(Date(timeIntervalSince1970: reset)))
    }

    func relative(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    func date(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().hour().minute().locale(language.locale))
    }

    func accessibilitySummary(_ window: AIUsageWindow, now: Date) -> String {
        accessibilitySummary(window, detail: reset(window, now: now))
    }

    func accessibilitySummary(_ window: AIUsageWindow, detail: String?) -> String {
        [title(window), language.format("剩餘 %@", percent(remaining(window))),
         language.format("已使用 %@", percent(window.usedPercent)), detail]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    private func duration(_ minutes: Int) -> String {
        Duration.seconds(Double(minutes) * 60)
            .formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated).locale(language.locale))
    }
}

private extension Array {
    var nilIfEmpty: Self? { isEmpty ? nil : self }
}

extension NotchNotice.Source {
    /// The service's colour on quotas and sessions; notices have their own.
    var usageTint: Color { self == .codex ? NotchAIUsageView.tint : NotchAIUsageView.claudeTint }
}
