import SwiftUI

/// The agents at work as animals at their desks: a cat for each Claude Code session, a penguin
/// for each Codex one, and a small bird beside them for every subagent they sent out. It changes
/// only on hook events; between them only the sprites move, and only while the panel is in sight.
struct NotchOfficeView: View {
    @ObservedObject var controller: NotchController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let tint = Color(red: 1, green: 0.8, blue: 0.5)
    private static let sceneHeight: CGFloat = 212
    static let contentHeight: CGFloat = sceneHeight + 12
    /// Desks past this many are counted in the corner instead of drawn.
    static let seatLimit = 8
    private static let rowLimit = 4

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var animates: Bool { controller.motion != .off && controller.isPanelInSight }

    /// The sessions that get a desk. Someone waiting for an answer always has one; the desks then
    /// keep the order the turns began in, so animals do not change places as they work.
    static func seated(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        AgentSession.ordered(sessions).prefix(seatLimit).sorted { ($0.started, $0.id) < ($1.started, $1.id) }
    }

    /// One row up to four desks, then two rows with the longer one behind.
    static func rows(_ sessions: [AgentSession]) -> [[AgentSession]] {
        guard sessions.count > rowLimit else { return sessions.isEmpty ? [] : [sessions] }
        let half = (sessions.count + 1) / 2
        return [Array(sessions.prefix(half)), Array(sessions.dropFirst(half))]
    }

    var body: some View {
        let seated = Self.seated(controller.agentSessions.values)
        let rows = Self.rows(seated)
        let hidden = controller.agentSessions.count - seated.count
        return Group {
            if rows.isEmpty {
                resting
            } else {
                VStack(spacing: 4) {
                    if hidden > 0 {
                        Text(verbatim: language.format("還有 %d 個工作階段", hidden))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .frame(height: 11)
                    }
                    ForEach(rows, id: \.first?.id) { row in
                        HStack(spacing: 6) {
                            ForEach(row) { session in
                                OfficeDesk(controller: controller, session: session, isLarge: rows.count == 1,
                                           animates: animates)
                                    .frame(maxWidth: 160)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .frame(height: Self.sceneHeight)
        .background { OfficeRoom(showsWindows: rows.count < 2).allowsHitTesting(false).accessibilityHidden(true) }
        .animation(reduceMotion || !animates ? nil : .easeOut(duration: 0.3), value: seated.map(\.id))
        .padding(.horizontal, 16)
        .foregroundStyle(.white)
    }

    // MARK: Nobody at work

    private var resting: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            Text(language.text("大家都在休息"))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
            if controller.codexNoticesEnabled || controller.claudeNoticesEnabled {
                Text(language.text("Codex 或 Claude Code 開始工作時，牠們會回到座位。"))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Button {
                    controller.settingsCategory = .notifications
                    controller.showSettings()
                } label: {
                    Label(language.text("連接 Codex 或 Claude Code"), systemImage: "gearshape")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Self.tint)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .hoverHighlight(Capsule(), tint: Self.tint, resting: 0.14, hover: 0.12)
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(NotchNotice.Source.allCases, id: \.self) { source in
                    if let pet = controller.officePet(source) {
                        PetArtwork(pet: pet, pose: .sleep, animates: animates, tint: source.officeTint, standsOnFloor: true)
                            .frame(width: 60, height: 60)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.bottom, 12)
    }
}

/// One agent: what it is doing in a bubble, the animal with its birds, and the project on the desk.
private struct OfficeDesk: View {
    @ObservedObject var controller: NotchController
    let session: AgentSession
    /// A single row of desks leaves room for a request and its buttons.
    let isLarge: Bool
    let animates: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var asking: Bool { session.state == .askedForApproval }
    private var pending: PendingApproval? { asking ? controller.pendingApprovals[session.id] : nil }
    private var tint: Color { asking ? StatusTone.warning.tint : session.source.usageTint }
    private var name: String { session.project ?? session.source.fullName }

    var body: some View {
        VStack(spacing: 0) {
            bubble
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 4)
            Group {
                if hint == nil {
                    // Nowhere to go, as in a session over SSH: not a button, and not dimmed like one that is off.
                    desk.accessibilityElement()
                } else {
                    Button(action: activate) {
                        desk.hoverHighlight(RoundedRectangle(cornerRadius: 8), hover: 0.08)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 3)
            .modifier(MinuteHelp(text: tooltip))
            .accessibilityLabel([session.source.fullName, name, doing].joined(separator: ", "))
            .accessibilityHint(hint ?? "")
        }
    }

    // MARK: The bubble

    @ViewBuilder private var bubble: some View {
        if let pending {
            // Allow shows only beside the whole request. One that does not fit opens the card instead,
            // so nobody approves the half of a command that happened to fit.
            ViewThatFits(in: .vertical) {
                if isLarge {
                    OfficeRequest(request: pending.request, language: language) { allow in
                        controller.answerApproval(session: session.id, allow: allow)
                    }
                    .id(pending.connection)
                }
                Button { controller.reviewApproval(session: session.id) } label: {
                    line(icon: "hand.raised.fill", text: language.text("查看請求"))
                        .hoverHighlight(RoundedRectangle(cornerRadius: 8), tint: tint, resting: 0.14, hover: 0.14)
                }
                .buttonStyle(.plain)
            }
        } else {
            line(icon: asking ? "hand.raised.fill" : session.isAwaitingHelpers ? "hourglass" : session.activity?.kind.icon ?? "ellipsis",
                 text: doing, short: session.isAwaitingHelpers || asking ? nil : session.activity?.object)
                .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 8))
                .help(doing)
                .accessibilityHidden(true)
        }
    }

    /// The icon already tells reading from editing, so a narrow desk drops the verb before it
    /// shortens the file's name.
    private func line(icon: String, text: String, short: String? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            ViewThatFits(in: .horizontal) {
                Text(verbatim: text)
                Text(verbatim: short ?? text).truncationMode(.middle)
            }
        }
        .font(.system(size: 10.5, weight: asking ? .semibold : .regular))
        .foregroundStyle(asking ? tint : .white.opacity(0.82))
        .lineLimit(1)
        .padding(.horizontal, 7)
        .frame(height: 21)
    }

    // MARK: The desk

    private var desk: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 3) {
                if let pet = controller.officePet(session.source) {
                    PetArtwork(pet: pet, pose: pose(of: pet), animates: animates,
                               tint: asking ? tint : session.source.officeTint, standsOnFloor: true)
                        .frame(width: isLarge ? 60 : 36, height: isLarge ? 60 : 36)
                }
                birds
            }
            RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.8)).frame(height: 4)
            Text(verbatim: name)
                .font(.system(size: isLarge ? 11 : 10, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .truncationMode(.middle)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .frame(height: 17)
        }
    }

    private func pose(of pet: NotchPetDefinition) -> NotchPetPose {
        if asking { return pet.motion(.poke) == nil ? .walk : .poke }
        return session.isAwaitingHelpers ? .sleep : .walk
    }

    @ViewBuilder private var birds: some View {
        let limit = isLarge ? 3 : 2
        if !session.helpers.isEmpty, let bird = controller.officeHelperPet {
            let size: CGFloat = isLarge ? 19 : 13
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(session.helpers.prefix(limit)) { _ in
                    PetArtwork(pet: bird, pose: .walk, animates: animates, tint: .white.opacity(0.9), standsOnFloor: true)
                        .frame(width: size, height: size)
                        // Out from beside the agent, and off into the air when done.
                        .transition(.asymmetric(insertion: .offset(x: -18).combined(with: .opacity),
                                                removal: .offset(x: 6, y: -22).combined(with: .opacity)))
                }
                if session.helpers.count > limit {
                    Text(verbatim: "+\(session.helpers.count - limit)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize()
                }
            }
            .animation(reduceMotion || !animates ? nil : .easeOut(duration: 0.35), value: session.helpers.map(\.id))
        }
    }

    // MARK: Words

    private var doing: String {
        if asking { return language.text("要求批准") }
        if session.isAwaitingHelpers { return language.text("等待子代理") }
        guard let activity = session.activity else { return language.text("思考中") }
        return language.format(activity.kind.format, activity.object)
    }

    /// Everything the desk had to shorten: the project, the step, and what each subagent does.
    private func tooltip(at now: Date) -> String {
        let elapsed = AgentSession.elapsed(since: session.started, now: now, language: language)
        var lines = [[session.source.fullName, name, elapsed].joined(separator: " · "), doing]
        for helper in session.helpers {
            let title = helper.name ?? language.text("子代理")
            lines.append("• " + title + (helper.activity.map { " · " + language.format($0.kind.format, $0.object) } ?? ""))
        }
        if let hint { lines.append(hint) }
        return lines.joined(separator: "\n")
    }

    private var hint: String? {
        if pending != nil { return language.text("查看請求") }
        return AgentApp.running(session.appID).map { language.format("切換到 %@", $0.localizedName ?? $0.bundleIdentifier ?? "") }
    }

    private func activate() {
        if pending != nil {
            controller.reviewApproval(session: session.id)
        } else {
            controller.switchToAgent(appID: session.appID)
        }
    }
}

/// Help that says how long a turn has run, brought up to date each minute.
private struct MinuteHelp: ViewModifier {
    let text: (Date) -> String

    func body(content: Content) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in content.help(text(context.date)) }
    }
}

/// A whole request with its buttons, for the ones short enough to read on a desk.
private struct OfficeRequest: View {
    let request: AgentApproval.Request
    let language: SettingsLanguage
    let answer: (Bool) -> Void
    /// A click aimed at what was here before must not answer, as on the card below the notch.
    private var shownAt = State(wrappedValue: Date.now)

    init(request: AgentApproval.Request, language: SettingsLanguage, answer: @escaping (Bool) -> Void) {
        self.request = request
        self.language = language
        self.answer = answer
    }

    var body: some View {
        let tint = StatusTone.warning.tint
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "hand.raised.fill").font(.system(size: 9, weight: .semibold))
                Text(verbatim: request.tool).fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(tint)
            if !request.summary.isEmpty {
                Text(verbatim: request.summary)
                    .font(.system(size: 10, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 5) {
                button("拒絕", allow: false)
                button("允許", allow: true)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(tint.opacity(0.5)).allowsHitTesting(false) }
        .help(request.detail ?? "")
        .onAppear { shownAt.wrappedValue = .now }
    }

    private func button(_ title: String, allow: Bool) -> some View {
        let tint = StatusTone.warning.tint
        return Button {
            guard Date.now.timeIntervalSince(shownAt.wrappedValue) >= NotchController.approvalClickDelay else { return }
            answer(allow)
        } label: {
            Text(language.text(title))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(allow ? .black : .white)
                .fixedSize()
                .padding(.horizontal, 9)
                .frame(height: 20)
                .hoverHighlight(Capsule(), tint: allow ? tint : .white, resting: allow ? 0.85 : 0.16, hover: 0.15)
        }
        .buttonStyle(.plain)
    }
}

/// The room behind the desks: a night window or two and a wooden floor.
private struct OfficeRoom: View {
    /// Two rows of desks cover the wall, so the windows would only show through the bubbles.
    let showsWindows: Bool

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.27), Color(red: 0.21, green: 0.21, blue: 0.33)],
                           startPoint: .top, endPoint: .bottom)
            if showsWindows {
                HStack(spacing: 64) {
                    ForEach(0..<3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color(red: 0.42, green: 0.56, blue: 0.82).opacity(0.2))
                            .overlay(alignment: .topTrailing) {
                                if index == 2 {
                                    Circle().fill(Color(red: 1, green: 0.93, blue: 0.75).opacity(0.75)).frame(width: 11).padding(7)
                                }
                            }
                            .overlay { Rectangle().fill(.black.opacity(0.22)).frame(width: 2) }
                            .frame(width: 70, height: 40)
                    }
                }
                .padding(.top, 10)
            }
            Rectangle()
                .fill(Color(red: 0.38, green: 0.27, blue: 0.22).opacity(0.7))
                .frame(height: 27)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

private extension NotchNotice.Source {
    /// The animal's coat: the service's colour, paler so the pixels stay readable.
    var officeTint: Color {
        self == .codex ? Color(red: 0.82, green: 0.97, blue: 0.91) : Color(red: 1, green: 0.87, blue: 0.78)
    }
}

extension NotchController {
    /// The office's staff are built-in pets, whichever pet sits beside the notch.
    func officePet(_ source: NotchNotice.Source) -> NotchPetDefinition? {
        pet(source == .codex ? "waddlePenguin" : "chubbyCat")
    }

    var officeHelperPet: NotchPetDefinition? { pet("snowSparrow") }

    private func pet(_ id: String) -> NotchPetDefinition? { petCatalog.pets.first { $0.id == id } }
}
