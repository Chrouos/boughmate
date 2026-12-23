import SwiftUI

/// The agents at work, a row each: a cat for a Claude Code session and a penguin for a Codex one,
/// what it is doing and for how long, its subagents, and a request it waits on. It changes only on
/// hook events; between them only the sprites move, and only while the panel is in sight.
struct NotchAgentsView: View {
    @ObservedObject var controller: NotchController

    static let tint = Color(red: 1, green: 0.8, blue: 0.5)
    static let helperLimit = 3
    private static let rowHeight: CGFloat = 46
    private static let helperHeight: CGFloat = 18
    private static let requestHeight: CGFloat = 56
    private static let spacing: CGFloat = 6
    private static let hookNoteHeight: CGFloat = 26
    private static let restingHeight: CGFloat = 152
    /// About seven plain rows; more of them scroll.
    private static let listLimit: CGFloat = 360

    private var language: SettingsLanguage { controller.settingsLanguage }

    /// Those waiting for an answer first, then in the order their turns began, so rows keep their
    /// places as agents work.
    static func ordered(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        sessions.sorted {
            $0.state != $1.state ? $0.state == .askedForApproval : ($0.started, $0.id) < ($1.started, $1.id)
        }
    }

    static func height(of session: AgentSession, hasRequest: Bool) -> CGFloat {
        let helpers = min(session.helpers.count, helperLimit) + (session.helpers.count > helperLimit ? 1 : 0)
        return rowHeight + (helpers > 0 ? CGFloat(helpers) * helperHeight + 6 : 0) + (hasRequest ? requestHeight : 0)
    }

    /// The page follows its rows, so one agent does not leave a tall empty panel.
    @MainActor
    static func contentHeight(_ controller: NotchController) -> CGFloat {
        let sessions = controller.agentSessions.values
        guard !sessions.isEmpty else { return restingHeight }
        let rows = sessions.map { height(of: $0, hasRequest: request(of: $0, controller) != nil) }.reduce(0, +)
        return min(rows + CGFloat(sessions.count - 1) * spacing, listLimit) + 12
            + (staleHookSource(controller) == nil ? 0 : hookNoteHeight)
    }

    @MainActor
    fileprivate static func request(of session: AgentSession, _ controller: NotchController) -> PendingApproval? {
        session.state == .askedForApproval ? controller.pendingApprovals[session.id] : nil
    }

    /// An agent at work whose hooks an earlier version wrote, so its steps never arrive.
    @MainActor
    private static func staleHookSource(_ controller: NotchController) -> NotchNotice.Source? {
        NotchNotice.Source.allCases.first { source in
            controller.hookStates[source] == .outdated && controller.agentSessions.values.contains { $0.source == source }
        }
    }

    var body: some View {
        let sessions = Self.ordered(controller.agentSessions.values)
        Group {
            if sessions.isEmpty {
                resting
            } else {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: Self.spacing) {
                            ForEach(sessions) { session in
                                AgentRow(controller: controller, session: session,
                                         pending: Self.request(of: session, controller), layout: layout(sessions))
                                    .frame(height: Self.height(of: session, hasRequest: Self.request(of: session, controller) != nil),
                                           alignment: .top)
                            }
                        }
                    }
                    if let source = Self.staleHookSource(controller) { hookNote(source) }
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.refreshHookStates()
        }
    }

    /// Where everything on the page sits. When it changes, what is under the pointer changed too.
    private func layout(_ sessions: [AgentSession]) -> [String] {
        sessions.map { "\($0.id) \($0.helpers.count) \(Self.request(of: $0, controller)?.connection ?? 0)" }
    }

    private func openSettings() {
        controller.settingsCategory = .notifications
        controller.showSettings()
    }

    private func hookNote(_ source: NotchNotice.Source) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(StatusTone.warning.tint)
            Text(verbatim: source.fullName + " · " + language.text("hook 需要更新，看不到完整動作"))
                .foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 4)
            settingsButton("更新 hook")
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .frame(height: Self.hookNoteHeight, alignment: .bottom)
    }

    private func settingsButton(_ title: String) -> some View {
        Button(action: openSettings) {
            Text(language.text(title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Self.tint)
                .fixedSize()
                .padding(.horizontal, 9)
                .frame(height: 20)
                .hoverHighlight(Capsule(), tint: Self.tint, resting: 0.14, hover: 0.12)
        }
        .buttonStyle(.plain)
    }

    // MARK: Nobody at work

    /// Says for each agent whether it would show up here, from its hooks rather than from the
    /// notification switches: sessions arrive with those off too.
    private var resting: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            Text(language.text("目前沒有助理在工作"))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .frame(height: 24)
            TimelineView(.everyMinute) { context in
                VStack(spacing: Self.spacing) {
                    ForEach(NotchNotice.Source.allCases, id: \.self) { source in
                        let state = controller.hookStates[source] ?? .notInstalled
                        HStack(spacing: 10) {
                            AgentAvatar(controller: controller, source: source, pose: .sleep, tint: source.agentTint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: source.fullName)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                Text(verbatim: controller.hookCaption(for: source, state: state, now: max(context.date, .now)))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .lineLimit(1)
                            Spacer(minLength: 4)
                            if state != .installed { settingsButton(state == .outdated ? "更新 hook" : "設定 hook") }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: Self.rowHeight)
                        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityElement(children: .contain)
                    }
                }
            }
        }
    }
}

/// The animal that stands for an agent, on a tile in its colour.
private struct AgentAvatar: View {
    @ObservedObject var controller: NotchController
    let source: NotchNotice.Source
    let pose: NotchPetPose
    let tint: Color

    var body: some View {
        Group {
            if let pet = controller.agentPet(source) {
                PetArtwork(pet: pet, pose: pet.motion(pose) == nil ? .walk : pose, animates: controller.animatesAgents, tint: tint)
            }
        }
        .frame(width: 34, height: 34)
        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
    }
}

private struct AgentRow: View {
    @ObservedObject var controller: NotchController
    let session: AgentSession
    let pending: PendingApproval?
    let layout: [String]

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var asking: Bool { session.state == .askedForApproval }
    private var tint: Color { asking ? StatusTone.warning.tint : session.source.agentTint }
    private var name: String { session.project ?? session.source.fullName }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(alignment: .leading, spacing: 0) {
            if let app = AgentApp.running(session.appID) {
                Button { controller.switchToAgent(appID: session.appID) } label: {
                    summary(app).hoverHighlight(shape, hover: 0.06)
                }
                .buttonStyle(.plain)
                .accessibilityHint(language.format("切換到 %@", app.localizedName ?? app.bundleIdentifier ?? ""))
            } else {
                // Nowhere to go, as in a session over SSH.
                summary(nil).accessibilityElement(children: .combine)
            }
            if let pending {
                AgentRequest(request: pending.request, language: language, layout: layout) { allow in
                    controller.answerApproval(session: session.id, allow: allow)
                } review: {
                    controller.reviewApproval(session: session.id)
                }
                .id(pending.connection)
                .padding(.leading, 54)
                .padding(.trailing, 10)
            }
            ForEach(session.helpers.prefix(NotchAgentsView.helperLimit)) { helper in
                helperLine(helper.name ?? language.text("子代理"), doing: helper.activity)
            }
            if session.helpers.count > NotchAgentsView.helperLimit {
                helperLine(language.format("還有 %d 個子代理", session.helpers.count - NotchAgentsView.helperLimit), doing: nil)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(asking ? StatusTone.warning.cardFill : .white.opacity(0.05), in: shape)
        .overlay { shape.strokeBorder(asking ? StatusTone.warning.cardBorder : .clear).allowsHitTesting(false) }
    }

    private func summary(_ app: NSRunningApplication?) -> some View {
        HStack(spacing: 10) {
            AgentAvatar(controller: controller, source: session.source, pose: pose, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .truncationMode(.middle)
                    if session.project != nil {
                        Text(verbatim: session.source.fullName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(session.source.agentTint.opacity(0.85))
                            .fixedSize()
                    }
                }
                HStack(spacing: 5) {
                    Image(systemName: icon).font(.system(size: 9, weight: .semibold)).frame(width: 12)
                    Text(verbatim: doing).truncationMode(.middle)
                }
                .font(.system(size: 11, weight: asking ? .semibold : .regular))
                .foregroundStyle(asking ? tint : .white.opacity(0.75))
                .help(doing)
            }
            Spacer(minLength: 6)
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(verbatim: AgentSession.elapsed(since: session.started, now: context.date, language: language))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize()
            }
            if let app {
                Group {
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().interpolation(.high)
                    } else {
                        Image(systemName: "macwindow").resizable().scaledToFit()
                    }
                }
                .frame(width: 20, height: 20)
                .help(language.format("切換到 %@", app.localizedName ?? app.bundleIdentifier ?? ""))
                .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 46)
        .contentShape(Rectangle())
    }

    private func helperLine(_ name: String, doing: AgentActivity?) -> some View {
        HStack(spacing: 6) {
            if let bird = controller.agentHelperPet {
                PetArtwork(pet: bird, pose: .walk, animates: controller.animatesAgents, tint: .white.opacity(0.8))
                    .frame(width: 14, height: 14)
            }
            Text(verbatim: name).fontWeight(.medium).foregroundStyle(.white.opacity(0.8)).layoutPriority(1)
            if let doing {
                Text(verbatim: language.format(doing.kind.format, doing.object))
                    .foregroundStyle(.white.opacity(0.6))
                    .truncationMode(.middle)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .padding(.leading, 54)
        .padding(.trailing, 10)
        .frame(height: 18)
        .accessibilityElement(children: .combine)
    }

    /// The pose tells work from looking around, so the picture says something the icon does not.
    private var pose: NotchPetPose {
        if asking { return .poke }
        if session.isAwaitingHelpers { return .sleep }
        switch session.activity?.kind {
        case .run, .edit: return .run
        case .delegate: return .mail
        default: return .walk
        }
    }

    private var icon: String {
        if asking { return "hand.raised.fill" }
        return session.isAwaitingHelpers ? "hourglass" : session.activity?.kind.icon ?? "ellipsis"
    }

    private var doing: String {
        if asking { return language.text("要求批准") }
        if session.isAwaitingHelpers { return language.text("等待子代理") }
        guard let activity = session.activity else {
            // Without steps nobody knows whether it thinks or works.
            let hasSteps = controller.showsAgentActivity && controller.hookStates[session.source] != .outdated
            return language.text(hasSteps ? "思考中" : "工作中")
        }
        return language.format(activity.kind.format, activity.object)
    }
}

/// A request in its row. Allow shows only beside everything the card would show; a longer request
/// opens the card, so nobody approves the part of a command that happened to fit.
private struct AgentRequest: View {
    let request: AgentApproval.Request
    let language: SettingsLanguage
    let layout: [String]
    let answer: (Bool) -> Void
    let review: () -> Void
    private typealias DateValue = State<Date>
    @DateValue private var settledAt = Date.now

    init(request: AgentApproval.Request, language: SettingsLanguage, layout: [String],
         answer: @escaping (Bool) -> Void, review: @escaping () -> Void) {
        self.request = request
        self.language = language
        self.layout = layout
        self.answer = answer
        self.review = review
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            HStack(spacing: 8) {
                text.fixedSize(horizontal: false, vertical: true)
                button("拒絕", tint: .white, resting: 0.16) { answer(false) }
                button("允許", tint: StatusTone.warning.tint, resting: 0.85) { answer(true) }
            }
            HStack(spacing: 8) {
                text.lineLimit(2).truncationMode(.tail)
                button("查看完整請求", tint: .white, resting: 0.16, action: review)
            }
        }
        .frame(height: 50, alignment: .top)
        .padding(.bottom, 6)
        .onAppear { settledAt = .now }
        .onChange(of: layout) { settledAt = .now }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: request.tool).fontWeight(.semibold).foregroundStyle(StatusTone.warning.tint)
            if let detail = request.detail { Text(verbatim: detail).foregroundStyle(.white.opacity(0.7)) }
            if !request.summary.isEmpty {
                Text(verbatim: request.summary).font(.system(size: 11, design: .monospaced))
            }
        }
        .font(.system(size: 11))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ title: String, tint: Color, resting: Double, action: @escaping () -> Void) -> some View {
        Button {
            // A click aimed at what was here before the rows moved must not answer.
            guard Date.now.timeIntervalSince(settledAt) >= NotchController.approvalClickDelay else { return }
            action()
        } label: {
            Text(language.text(title))
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(resting > 0.5 ? .black : .white)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 22)
                .hoverHighlight(Capsule(), tint: tint, resting: resting, hover: 0.15)
        }
        .buttonStyle(.plain)
    }
}

private extension NotchNotice.Source {
    /// The animal's coat: the service's colour, paler so the pixels stay readable.
    var agentTint: Color {
        self == .codex ? Color(red: 0.82, green: 0.97, blue: 0.91) : Color(red: 1, green: 0.87, blue: 0.78)
    }
}

extension NotchController {
    fileprivate var animatesAgents: Bool { motion != .off && isPanelInSight }

    /// Agents are always these built-in pets, whichever pet sits beside the notch.
    fileprivate func agentPet(_ source: NotchNotice.Source) -> NotchPetDefinition? {
        pet(source == .codex ? "waddlePenguin" : "chubbyCat")
    }

    fileprivate var agentHelperPet: NotchPetDefinition? { pet("snowSparrow") }

    private func pet(_ id: String) -> NotchPetDefinition? { petCatalog.pets.first { $0.id == id } }
}
