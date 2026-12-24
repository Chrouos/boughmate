import SwiftUI

/// The agents at work as a circle left of the collapsed bar: the project's animal in a ring of its
/// agent's colour, with a count when more than one is at work, yellow with a mark while one waits
/// for approval, and for a moment a tick when one finishes, or its new level. The animal stands still
/// but for a hop when it turns to another kind of work, so it costs nothing between hook events.
struct CompactAgentButton: View {
    @ObservedObject var controller: NotchController
    let diameter: CGFloat
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Spelled out for the CI toolchain, like the other views with private state.
    init(controller: NotchController, diameter: CGFloat, action: @escaping () -> Void) {
        self.controller = controller
        self.diameter = diameter
        self.action = action
    }

    private var sessions: [AgentSession] { AgentSession.ordered(controller.agentSessions.values) }

    /// Whoever waits for approval, or the last to begin. The last to act would change with every
    /// step when several work at once.
    static func shown(_ sessions: some Collection<AgentSession>) -> AgentSession? {
        QuestLayout.ordered(sessions).first { $0.state == .askedForApproval }
            ?? sessions.max { ($0.started, $0.id) < ($1.started, $1.id) }
    }

    var body: some View {
        let sessions = sessions, working = Self.shown(sessions)
        let asking = working?.state == .askedForApproval
        let won = asking ? nil : Self.winner(controller)
        let shown = won ?? working
        Button(action: action) {
            Group {
                if let won, won.leveledUp, let level = won.level {
                    self.level(level)
                } else if let shown {
                    badge(shown, asking: asking, won: won != nil, count: sessions.count)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Self.tooltip(controller))
        .accessibilityLabel(Self.label(controller))
    }

    /// Whose win the circle shows: a new level is worth more than whoever finished last.
    private static func winner(_ controller: NotchController) -> AgentSession? { controller.levelUp ?? controller.wins.last?.session }

    /// A line for everyone, in the order they need someone: whoever asks, whoever just finished, the rest.
    static func tooltip(_ controller: NotchController) -> String {
        let sessions = AgentSession.ordered(controller.agentSessions.values), language = controller.settingsLanguage
        let asking = sessions.filter { $0.state == .askedForApproval }, working = sessions.filter { $0.state != .askedForApproval }
        return (asking.map { describe($0, in: language) } + controller.wins.reversed().map { describe($0.session, won: true, in: language) }
            + working.map { describe($0, in: language) }).joined(separator: "\n")
    }

    /// Whoever the circle shows, and how many more are at work.
    static func label(_ controller: NotchController) -> String {
        let sessions = controller.agentSessions.values, language = controller.settingsLanguage
        let shown = shown(sessions), working = language.format("%d 個工作階段進行中", sessions.count)
        let summary: String = if let shown, shown.state == .askedForApproval {
            describe(shown, in: language)
        } else if let won = winner(controller) {
            describe(won, won: true, in: language) + (sessions.isEmpty ? "" : " · " + working)
        } else if let shown, sessions.count == 1 {
            describe(shown, in: language)
        } else {
            working
        }
        return language.format("%@，打開冒險", summary)
    }

    /// "Claude · boughmate · 工作中", or "Claude · boughmate · 做完了 · 升級了 Lv.3".
    private static func describe(_ session: AgentSession, won: Bool = false, in language: SettingsLanguage) -> String {
        let state = language.text(won ? "做完了" : session.state == .askedForApproval ? "要求批准" : "工作中")
        return [session.source.name, session.project, state, won && session.leveledUp ? session.levelText(in: language) : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func badge(_ session: AgentSession, asking: Bool, won: Bool, count: Int) -> some View {
        let sources = Set([session.source] + controller.agentSessions.values.map(\.source))
        let ring = asking ? StatusTone.warning.tint : sources.count > 1 ? .white : session.source.usageTint
        return ZStack {
            Circle().fill(ring.opacity(0.16))
            Circle().strokeBorder(ring.opacity(0.9), lineWidth: max(1.2, diameter * 0.05))
            animal(session, tint: asking ? StatusTone.warning.tint : nil)
        }
        .compactCircle(diameter)
        .overlay(alignment: .bottomTrailing) {
            if asking { mark("!", ring) } else if won { mark("✓", ring) } else if count > 1 { mark("\(count)", ring) }
        }
    }

    private func animal(_ session: AgentSession, tint: Color?) -> some View {
        let hops = controller.motion != .off && !reduceMotion
        return QuestSprite(controller: controller, animal: session.animal, pose: .walk, size: diameter * 0.74, tint: tint, isBadge: true)
            .phaseAnimator([0, -1, 0] as [CGFloat], trigger: hops ? session.activity?.kind : nil) { sprite, height in
                sprite.offset(y: height * diameter * 0.1)
            } animation: { _ in .easeOut(duration: 0.14) }
    }

    /// Black on the ring's colour, so it reads over the animal and over any wallpaper.
    private func mark(_ text: String, _ color: Color) -> some View {
        Text(verbatim: text)
            .font(.system(size: diameter * 0.29, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.black)
            .fixedSize()
            .padding(.horizontal, diameter * 0.07)
            .frame(minWidth: diameter * 0.35, minHeight: diameter * 0.35, maxHeight: diameter * 0.35)
            .background(color, in: Capsule())
            .overlay { Capsule().stroke(.black, lineWidth: max(1, diameter * 0.035)) }
    }

    private func level(_ level: Int) -> some View {
        ZStack {
            Circle().fill(NotchQuestView.tint.opacity(0.2))
            Circle().strokeBorder(NotchQuestView.tint, lineWidth: max(1.2, diameter * 0.05))
            VStack(spacing: -diameter * 0.04) {
                Image(systemName: "arrow.up").font(.system(size: diameter * 0.24, weight: .black))
                // A thin bar leaves room for the number alone.
                Text(verbatim: diameter < 28 ? "\(level)" : "Lv.\(level)")
                    .font(.system(size: diameter * (diameter < 28 ? 0.42 : 0.3), weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(NotchQuestView.tint)
            .padding(.horizontal, diameter * 0.1)
        }
        .compactCircle(diameter)
    }
}
