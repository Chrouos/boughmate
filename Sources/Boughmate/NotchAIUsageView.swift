import SwiftUI

struct NotchAIUsageView: View {
    @ObservedObject var controller: NotchController
    private var claudeUsage = State<ClaudeUsage.Snapshot?>(wrappedValue: nil)

    static let contentHeight: CGFloat = 258
    static let tint = Color(red: 0.57, green: 0.88, blue: 0.75)

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var format: CodexUsageFormat { CodexUsageFormat(language: language) }
    private var snapshot: CodexUsage.Snapshot? { controller.codexSnapshot }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(alignment: .leading, spacing: 12) {
                        accountHeader(now: context.date)
                        usageSection(width: geometry.size.width - 32, now: context.date)
                        claudeSection(width: geometry.size.width - 32, now: context.date)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
        .task(id: controller.codexRefreshMinutes) { await controller.monitorCodexUsage() }
        .task { reloadClaudeUsage() }
        .onReceive(DistributedNotificationCenter.default().publisher(for: ClaudeUsage.updated)) { _ in
            reloadClaudeUsage()
        }
    }

    private func reloadClaudeUsage() {
        claudeUsage.wrappedValue = try? ClaudeUsage.load()
    }

    private func claudeSection(width: CGFloat, now: Date) -> some View {
        let snapshot = claudeUsage.wrappedValue
        let tint = Color(red: 1, green: 0.66, blue: 0.48)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "asterisk")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Claude Code")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    if let snapshot {
                        Text(verbatim: language.text("上次回報") + " " + format.relative(snapshot.updatedAt, now: now))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                            .help(format.date(snapshot.updatedAt))
                    }
                }
            }
            if let snapshot {
                usageCards(snapshot.windows, width: width, now: now, marksExpiredReadings: true)
            } else {
                Text(language.text("設定 Claude Code 的 statusLine 後，完成一輪對話以取得額度。"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func accountHeader(now: Date) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "terminal")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Self.tint)
                .frame(width: 34, height: 34)
                .background(Self.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: "Codex")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    if let plan = snapshot?.account?.planType {
                        Text(verbatim: format.plan(plan))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(Self.tint)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .frame(height: 16)
                            .background(Self.tint.opacity(0.14), in: Capsule())
                    }
                }
                if let snapshot {
                    let identity = accountLabel(snapshot)
                    Text(verbatim: identity)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(identity)
                }
            }
            Spacer(minLength: 0)
            refreshButton(now: now)
        }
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
            .background(.white.opacity(0.08), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(controller.isRefreshingCodexUsage)
        .help(refreshHelp(now: now))
        .accessibilityLabel(language.text("查詢 Codex 額度"))
        .accessibilityValue(refreshHelp(now: now))
    }

    @ViewBuilder
    private func usageSection(width: CGFloat, now: Date) -> some View {
        if let snapshot, !snapshot.windows.isEmpty {
            usageCards(snapshot.windows, width: width, now: now)
        } else {
            statusCard
        }
    }

    private func usageCards(_ windows: [AIUsageWindow], width: CGFloat, now: Date,
                            marksExpiredReadings: Bool = false) -> some View {
        let sideBySide = windows.count > 1 && width >= 380
        let layout = sideBySide ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        return layout {
            ForEach(windows.indices, id: \.self) { index in
                let window = windows[index]
                usageCard(window, now: now, isExpired: marksExpiredReadings && window.isExpired(at: now))
            }
        }
    }

    private func usageCard(_ window: AIUsageWindow, now: Date, isExpired: Bool) -> some View {
        let tone: StatusTone = isExpired ? .unavailable : .codex(window.usedPercent)
        let shape = RoundedRectangle(cornerRadius: 14)
        let remaining = max(0, 100 - window.usedPercent)
        let reset = isExpired ? language.text("讀值已過期") : format.reset(window, now: now)
        return HStack(spacing: 12) {
            CodexUsageRing(fraction: window.usedPercent / 100, tint: tone.tint, lineWidth: 5) {
                Text(verbatim: format.percent(window.usedPercent, symbol: false))
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: format.title(window))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Text(verbatim: language.text("剩餘") + " " + format.percent(remaining))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.72))
                if let reset {
                    Text(verbatim: reset)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .help(format.resetDate(window) ?? "")
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .background(tone.cardFill, in: shape)
        .overlay { shape.strokeBorder(tone.cardBorder).allowsHitTesting(false) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(format.accessibilitySummary(window, detail: reset))
    }

    private var statusCard: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        let isProblem = switch controller.codexUsage {
        case .executableNotFound, .unavailable: !controller.isRefreshingCodexUsage
        default: false
        }
        return HStack(spacing: 10) {
            Group {
                if controller.isRefreshingCodexUsage {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: isProblem ? "exclamationmark.triangle" : "chart.bar.xaxis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isProblem ? StatusTone.warning.tint : .white.opacity(0.6))
                }
            }
            .frame(width: 24)
            .accessibilityHidden(true)
            Text(statusLabel)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .background(.white.opacity(0.05), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1)).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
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
        return "\(language.text("上次更新")) \(format.relative(updated, now: now))"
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

    func percent(_ value: Double, symbol: Bool = true) -> String {
        let text = (value / 100).formatted(.percent.precision(.fractionLength(0)).locale(language.locale))
        return symbol ? text : text.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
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
        return language == .english ? "Resets \(relative)" : "\(relative)重設"
    }

    func resetDate(_ window: AIUsageWindow) -> String? {
        guard let reset = window.resetsAt, reset > 0 else { return nil }
        return "\(language.text("重設時間")) \(date(Date(timeIntervalSince1970: reset)))"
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
        [title(window), language.text("已使用") + " " + percent(window.usedPercent), detail]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    private func duration(_ minutes: Int) -> String {
        Duration.seconds(Double(minutes) * 60)
            .formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated).locale(language.locale))
    }
}
