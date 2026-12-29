import AppKit
import SwiftUI

/// A request the notch can answer: who asks, what the call will do, and Allow or Deny, or the
/// question with its options, or the plan. The agent's app, or a plain button without one, hands
/// the request back to the agent's window.
struct ApprovalCard: View {
    @ObservedObject var controller: NotchController
    let notice: NotchNotice
    let pending: PendingApproval
    let maxWidth: CGFloat
    private typealias SeenState = State<PendingApproval.Face?>
    /// The last request, or question of one, whose end has been on screen.
    @SeenState private var seenApproval: PendingApproval.Face?

    static let allowTint = Color(red: 0.54, green: 0.92, blue: 0.72)

    // Spelled out for the CI toolchain, like the other views with private state.
    init(controller: NotchController, notice: NotchNotice, pending: PendingApproval, maxWidth: CGFloat) {
        self.controller = controller
        self.notice = notice
        self.pending = pending
        self.maxWidth = maxWidth
    }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var tint: Color { notice.source.tint }
    private var scale: CGFloat { controller.approvalCardScale }

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * scale) {
            // Which project asks matters more than the countdown's wording, so that gives way first.
            ViewThatFits(in: .horizontal) {
                header(spellsOutCountdown: true, showsParent: true)
                header(spellsOutCountdown: false, showsParent: true)
                header(spellsOutCountdown: true)
                header(spellsOutCountdown: false)
            }
            .lineLimit(1)
            content
                .id(pending.face)
                .frame(maxHeight: .infinity, alignment: .top)
            buttons
        }
        .padding(.horizontal, 10 * scale)
        .padding(.vertical, 8 * scale)
        .frame(width: min(controller.approvalCardWidth, maxWidth), height: controller.approvalCardHeight)
        .background(.black, in: RoundedRectangle(cornerRadius: 16 * scale, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16 * scale, style: .continuous).strokeBorder(
                LinearGradient(colors: [tint.opacity(0.9), NotchNotice.Kind.approval.tint.opacity(0.7)],
                               startPoint: .leading, endPoint: .trailing),
                lineWidth: 1.2 * max(1, scale))
            .allowsHitTesting(false)
        }
        .shadow(color: tint.opacity(0.35), radius: 6 * scale, y: 1)
        .environment(\.locale, language.locale)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(pending.request.form.map { notice.source.name + " " + language.text($0.title) }
                            ?? notice.fullTitle(in: language))
    }

    private var hasSeenAll: Bool { seenApproval == pending.face }

    private var buttons: some View {
        HStack(spacing: 6 * scale) {
            // The hint needs the room more than a button that can do with its symbol.
            handBackButton.layoutPriority(-1)
            Spacer(minLength: 4 * scale).layoutPriority(-1)
            if let draft = pending.draft {
                if !hasSeenAll { scrollHint }
                questionButtons(draft)
            } else {
                let isPlan = pending.request.form != nil
                if !hasSeenAll, !isPlan { scrollHint }
                decisionButtons(isPlan: isPlan)
            }
        }
    }

    private var scrollHint: some View {
        Label(language.text("往下捲看完整內容"), systemImage: "arrow.down")
            .font(.system(size: 10 * scale, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
            .lineLimit(1)
    }

    /// What accepting a plan does. The hint shares its line, since the buttons below need the width.
    private var planNote: some View {
        let note = language.text("接受後，Claude 修改檔案前仍會問你")
        return HStack(spacing: 6 * scale) {
            Label(note, systemImage: "hand.raised")
                .font(.system(size: 10 * scale, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .help(note)
                .layoutPriority(1)
            Spacer(minLength: 4 * scale)
            if !hasSeenAll { scrollHint }
        }
        .frame(height: (PlanText.noteHeight - 6) * scale)
    }

    /// Allow stays off until the end of the request has been on screen.
    @ViewBuilder
    private func decisionButtons(isPlan: Bool) -> some View {
        button(isPlan ? "退回計畫" : "拒絕", symbol: "xmark", filled: false,
               help: isPlan ? "退回後，Claude 會問你要改什麼" : nil) {
            controller.answerApprovalFromCard(notice, allow: false)
        }
        button(isPlan ? "接受計畫" : "允許", symbol: "checkmark", filled: true) {
            controller.answerApprovalFromCard(notice, allow: true)
        }
        .disabled(!hasSeenAll)
        .opacity(hasSeenAll ? 1 : 0.4)
    }

    private func header(spellsOutCountdown: Bool, showsParent: Bool = false) -> some View {
        HStack(spacing: 7 * scale) {
            Image(systemName: notice.source.icon)
                .font(.system(size: 10 * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20 * scale, height: 20 * scale)
                .background(tint.opacity(0.18), in: Circle())
            (Text(verbatim: notice.source.name)
                .font(.system(size: 12 * scale, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            + Text(verbatim: " " + language.text(pending.request.form?.title ?? "等待批准"))
                .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                .foregroundStyle(.white))
                .layoutPriority(2)
            NoticeFolder(notice: notice, scale: scale, showsParent: showsParent)
            Spacer(minLength: 4 * scale)
            let waiting = controller.notices.waiting.count
            WaitingNotices(count: waiting, scale: scale)
                .help(WaitingNotices.description(waiting, in: language) ?? "")
                .accessibilityLabel(WaitingNotices.description(waiting, in: language) ?? "")
                .layoutPriority(1)
            if pending.handsOver {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = max(0, Int(pending.deadline.timeIntervalSince(context.date).rounded(.up)))
                    let sentence = language.format("%@ 秒後交回終端機", "\(seconds)")
                    Text(verbatim: spellsOutCountdown ? sentence : language.format("%@ 秒", "\(seconds)"))
                        .font(.system(size: 10 * scale, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                        .help(sentence)
                        .accessibilityLabel(Text(verbatim: sentence))
                }
                .layoutPriority(1)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let onSeenAll = { seenApproval = pending.face }
        if let question = pending.question, let draft = pending.draft {
            QuestionForm(question: question, chosen: draft.choices[draft.step],
                         place: draft.choices.count > 1 ? (draft.step, draft.choices.count) : nil,
                         answersAtOnce: pending.answersAtOnce, tint: tint, scale: scale, language: language,
                         onSeenAll: onSeenAll) { controller.chooseFromCard(notice, pending, option: $0) }
        } else if case .plan(let plan) = pending.request.form {
            VStack(alignment: .leading, spacing: 6 * scale) {
                PlanText(plan: plan, scale: scale, onSeenAll: onSeenAll).equatable()
                planNote
            }
        } else {
            ApprovalRequestText(request: pending.request, tint: tint, scale: scale, language: language, onSeenAll: onSeenAll).equatable()
        }
    }

    /// Leaves the request to the agent's own window. The panel never takes the keyboard from the app
    /// in front, so an answer of one's own is typed there too.
    @ViewBuilder
    private var handBackButton: some View {
        if pending.questions != nil {
            button("到終端機輸入", symbol: "keyboard", filled: false, help: "到終端機輸入自己的答案") {
                controller.answerApprovalInAgent(notice)
            }
        } else if let app = AgentApp.running(notice.appID) {
            AgentAppButton(app: app, size: 20 * scale, language: language) { controller.answerApprovalInAgent(notice) }
        } else {
            button("交回終端機", symbol: "terminal", filled: false) {
                controller.answerApprovalInAgent(notice)
            }
        }
    }

    /// Nothing for a single choice, which its option already sends.
    @ViewBuilder
    private func questionButtons(_ draft: QuestionDraft) -> some View {
        if draft.step > 0 {
            button("上一題", symbol: "chevron.left", filled: false) {
                controller.turnQuestion(notice, pending, by: -1)
            }
        }
        if !draft.isLast {
            let canGoOn = !draft.choices[draft.step].isEmpty
            button("下一題", symbol: "chevron.right", filled: false) {
                controller.turnQuestion(notice, pending, by: 1)
            }
            .disabled(!canGoOn)
            .opacity(canGoOn ? 1 : 0.4)
        } else if !pending.answersAtOnce {
            button("送出", symbol: "paperplane.fill", filled: true) {
                controller.sendAnswersFromCard(notice, pending)
            }
            .disabled(!draft.isComplete)
            .opacity(draft.isComplete ? 1 : 0.4)
        }
    }

    /// A word on a capsule, or only its symbol when the card is narrow.
    private func button(_ title: String, symbol: String, filled: Bool, help: String? = nil,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Label(language.text(title), systemImage: symbol)
                Image(systemName: symbol)
            }
            .font(.system(size: 11 * scale, weight: .bold, design: .rounded))
            .foregroundStyle(filled ? AnyShapeStyle(.black) : AnyShapeStyle(.white))
            .lineLimit(1)
            .padding(.horizontal, 10 * scale)
            .frame(height: 22 * scale)
            .background(filled ? AnyShapeStyle(Self.allowTint.gradient) : AnyShapeStyle(.white.opacity(0.14)), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .hoverHighlight(Capsule())
        .help(language.text(help ?? title))
        .accessibilityLabel(language.text(title))
    }
}

/// The app the agent runs in, by its own icon, so one click goes back to answer it.
struct AgentAppButton: View {
    let app: NSRunningApplication
    let size: CGFloat
    let language: SettingsLanguage
    let action: () -> Void

    var body: some View {
        let name = app.localizedName ?? app.bundleIdentifier ?? ""
        return Button(action: action) {
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "macwindow").resizable().scaledToFit().padding(size * 0.2)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help(language.format("切換到 %@", name))
        .accessibilityLabel(language.format("切換到 %@", name))
    }
}

/// How many notices wait behind the one on show.
struct WaitingNotices: View {
    let count: Int
    let scale: CGFloat

    static func description(_ count: Int, in language: SettingsLanguage) -> String? {
        count > 0 ? language.format("還有 %@ 則通知", "\(count)") : nil
    }

    var body: some View {
        if count > 0 {
            Text(verbatim: "+\(count)")
                .font(.system(size: 9 * scale, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 5 * scale)
                .frame(height: 15 * scale)
                .background(.white.opacity(0.14), in: Capsule())
        }
    }
}

/// The folder an agent works in, after the notice's title. Its parent shows where there is room.
struct NoticeFolder: View {
    let notice: NotchNotice
    let scale: CGFloat
    var showsParent = false

    var body: some View {
        if let name = (showsParent ? notice.folder : nil) ?? notice.project ?? notice.folder {
            HStack(spacing: 4 * scale) {
                // A quota that reset puts its own name here.
                if notice.kind != .quotaReset {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 9 * scale))
                        .foregroundStyle(.white.opacity(0.5))
                        .accessibilityHidden(true)
                }
                Text(verbatim: name)
                    .font(.system(size: 11 * scale, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .truncationMode(.middle)
            }
            .help(notice.folder ?? name)
        }
    }
}

extension NotchNotice {
    /// Its title and the project, where there is room for both.
    func fullTitle(in language: SettingsLanguage, form: ApprovalForm? = nil) -> String {
        [title(in: language, form: form), project].compactMap { $0 }.joined(separator: " · ")
    }
}

extension NotchNotice.Kind {
    var tint: Color { self == .approval ? Color(red: 1, green: 0.84, blue: 0.3) : Color(red: 0.54, green: 0.92, blue: 0.72) }
}

extension NotchNotice.Source {
    /// Each agent keeps its own colour; the status dot carries approval versus reply.
    var tint: Color {
        switch self {
        case .codex: Color(red: 0.62, green: 0.74, blue: 1)
        case .claude: Color(red: 0.89, green: 0.52, blue: 0.38)
        }
    }
}
