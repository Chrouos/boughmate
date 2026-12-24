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

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var sessions: [AgentSession] { AgentSession.ordered(controller.agentSessions.values) }

    /// Whoever waits for approval, or the last to begin. The last to act would change with every
    /// step when several work at once.
    static func shown(_ sessions: some Collection<AgentSession>) -> AgentSession? {
        let ordered = QuestLayout.ordered(sessions)
        return ordered.first { $0.state == .askedForApproval } ?? ordered.last
    }

    var body: some View {
        let sessions = sessions, working = Self.shown(sessions)
        let asking = working?.state == .askedForApproval
        let won = asking ? nil : controller.wins.last?.session
        let shown = won ?? working
        Button(action: action) {
            Group {
                if !asking, let level = controller.levelUp?.level {
                    self.level(level)
                } else if let shown {
                    badge(shown, asking: asking, won: won != nil, count: sessions.count)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(sessions.map(describe).joined(separator: "\n"))
        .accessibilityLabel(label(working, count: sessions.count))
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

    /// "Claude · boughmate · 工作中" for the tooltip and the spoken label.
    private func describe(_ session: AgentSession) -> String {
        let state = language.text(session.state == .askedForApproval ? "要求批准" : "工作中")
        return [session.source.name, session.project, state].compactMap { $0 }.joined(separator: " · ")
    }

    private func label(_ shown: AgentSession?, count: Int) -> String {
        // The one waiting for approval is named first, since it is the one that needs someone.
        let summary: String = if let shown, count == 1 || shown.state == .askedForApproval {
            describe(shown)
        } else if count > 1 {
            language.format("%d 個工作階段進行中", count)
        } else {
            [controller.wins.last?.session.title, language.text(controller.levelUp == nil ? "做完了" : "升級了")].compactMap { $0 }.joined(separator: " · ")
        }
        return language.format("%@，打開冒險", summary)
    }
}
