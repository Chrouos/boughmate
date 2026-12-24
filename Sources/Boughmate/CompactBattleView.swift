import SwiftUI

/// What fits in the collapsed bar beside the fight. The fighters always show; the names join them
/// once there is room to read them.
struct CompactBattleLayout: Equatable {
    private static let textRoom: CGFloat = 80
    private static let minimumTextWidth: CGFloat = 40

    let cameraWidth: CGFloat
    let height: CGFloat

    /// Keeps the fighters off the bar's rounded corners.
    static let edge: CGFloat = 8

    var minimumWidth: CGFloat { cameraWidth + 2 * (Self.fightWidth(height: height) + Self.edge) }
    var automaticWidth: CGFloat { minimumWidth + 2 * Self.textRoom }

    /// The fighters grow with the bar.
    static func animalSize(height: CGFloat) -> CGFloat { min(48, max(10, height - 4)) }
    /// The room for an animal and its weapon, and as much for what it fights.
    static func fightWidth(height: CGFloat) -> CGFloat { (animalSize(height: height) * 1.65).rounded() }

    static func textWidth(side: CGFloat, height: CGFloat) -> CGFloat? {
        let room = side - fightWidth(height: height) - 12
        return room >= minimumTextWidth ? room : nil
    }

    /// Two lines of text need this much height.
    static func showsLevel(height: CGFloat) -> Bool { height >= 26 }
    static func showsText(height: CGFloat) -> Bool { height >= 14 }

    /// Points for each pixel, in half points so the art stays crisp.
    static func unit(height: CGFloat, rows: Int, columns: Int) -> CGFloat {
        let room = min((animalSize(height: height) - 1) / CGFloat(rows), fightWidth(height: height) / CGFloat(columns))
        return max(0.5, (room * 2).rounded(.down) / 2)
    }
}

/// The quest in the collapsed bar: the project's animal on the left, what it fights on the right,
/// and each blow passing behind the camera between them. The right side says what the agent does.
struct CompactBattleView: View {
    @ObservedObject var controller: NotchController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Spelled out for the CI toolchain, like the other views with private state.
    init(controller: NotchController) { self.controller = controller }

    enum Scene: Equatable { case asking, levelUp, thinking, fighting }

    static func scene(_ session: AgentSession, levelUp: AgentSession?, thinks: Bool) -> Scene {
        if session.state == .askedForApproval { return .asking }
        if levelUp != nil { return .levelUp }
        return thinks ? .thinking : .fighting
    }

    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        let sessions = controller.agentSessions
        let working = CompactAgentButton.shown(sessions.values)
        // Someone waiting for an answer comes before the celebration.
        let shown = working?.state == .askedForApproval ? working : controller.levelUp ?? working
        if let shown {
            let scene = Self.scene(shown, levelUp: controller.levelUp, thinks: controller.isThinking(shown))
            GeometryReader { geometry in
                let side = max(0, (geometry.size.width - controller.cameraWidth) / 2)
                let height = geometry.size.height
                let text = CompactBattleLayout.showsText(height: height) ? CompactBattleLayout.textWidth(side: side, height: height) : nil
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        if let text { name(shown, others: max(0, sessions.count - 1), height: height).frame(width: text, alignment: .leading) }
                        hero(shown, scene: scene, height: height)
                    }
                    .padding(.leading, text == nil ? CompactBattleLayout.edge : 12)
                    .frame(width: side)
                    Color.clear.frame(width: controller.cameraWidth)
                    HStack(spacing: 0) {
                        foe(shown, scene: scene, height: height)
                        if let text { doing(shown, scene: scene).padding(.leading, 5).frame(width: text, alignment: .leading) }
                    }
                    .padding(.trailing, text == nil ? CompactBattleLayout.edge : 12)
                    .frame(width: side)
                }
                .animation(moves ? .easeInOut(duration: 0.25) : nil, value: scene)
                .animation(moves ? .easeInOut(duration: 0.25) : nil, value: shown.id)
            }
            .foregroundStyle(.white)
            .accessibilityElement()
            .accessibilityLabel([shown.source.fullName, shown.title, says(shown, scene)].joined(separator: " · "))
        } else {
            camp
        }
    }

    /// Nobody at work: the last to finish sleeps by a still fire, beside what the week came to.
    private var camp: some View {
        let last = controller.restingAgents.last { Date.now.timeIntervalSince($0.lastEvent) < NotchController.agentSessionTimeout }
        let log = controller.questLog.shown()
        let summary = log.map { language.format($0.isLast ? "上週完成 %d 輪" : "本週完成 %d 輪", $0.week.wins) }
            ?? language.text("休息中")
        return GeometryReader { geometry in
            let side = max(0, (geometry.size.width - controller.cameraWidth) / 2)
            let height = geometry.size.height, size = CompactBattleLayout.animalSize(height: height)
            let fight = CompactBattleLayout.fightWidth(height: height)
            let text = CompactBattleLayout.showsText(height: height) ? CompactBattleLayout.textWidth(side: side, height: height) : nil
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    if let text {
                        Group {
                            if let last {
                                name(last, others: 0, height: height)
                            } else {
                                Text(language.text("營地")).font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(NotchQuestView.tint)
                            }
                        }
                            .frame(width: text, alignment: .leading)
                    }
                    QuestSprite(controller: controller, animal: last?.animal ?? "napBear", pose: .sleep, size: size, holdsStill: true)
                        .frame(width: fight, height: size)
                }
                .padding(.leading, text == nil ? CompactBattleLayout.edge : 12)
                .frame(width: side)
                Color.clear.frame(width: controller.cameraWidth)
                HStack(spacing: 0) {
                    Campfire(burns: false).scaleEffect(size / 34).frame(width: fight, height: size)
                    if let text {
                        Text(verbatim: summary)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(CompactBattleLayout.showsLevel(height: height) ? 2 : 1)
                            .frame(width: text, alignment: .leading)
                    }
                }
                .padding(.trailing, text == nil ? CompactBattleLayout.edge : 12)
                .frame(width: side)
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .accessibilityElement()
        .accessibilityLabel([last?.title ?? language.text("營地"), summary].joined(separator: " · "))
    }

    private var moves: Bool { controller.animatesAgents && !reduceMotion }

    // MARK: The fight

    private func hero(_ session: AgentSession, scene: Scene, height: CGFloat) -> some View {
        let size = CompactBattleLayout.animalSize(height: height)
        let unit = CompactBattleLayout.unit(height: height, rows: 18, columns: 1)
        let pose: NotchPetPose = scene == .asking ? .poke : session.isAwaitingHelpers ? .sleep : .walk
        let strikes = scene == .fighting && !session.isAwaitingHelpers
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            MovingSprite(key: [AnyHashable(session.animal), "\(pose)"], motion: scene == .levelUp ? .cheer(size) : .lunge(size),
                         moves: moves && (strikes || scene == .levelUp)) {
                QuestSprite(controller: controller, animal: session.animal, pose: pose, size: size,
                            tint: scene == .asking ? StatusTone.warning.tint : nil, holdsStill: true)
            }
            if strikes {
                let weapon = Weapon(session.activity?.kind)
                MovingSprite(key: [AnyHashable("\(weapon)"), unit], motion: .swing(size), moves: moves) {
                    PixelSprite(art: weapon.art, unit: unit)
                }
                .offset(x: size + 3 * unit - CGFloat(weapon.art.width) * unit / 2, y: -4 * unit)
                .transition(.opacity)
                MovingSprite(key: unit, motion: .slash(size), moves: moves, isEffect: true) { PixelSprite(art: .slash, unit: unit) }
                    .offset(x: size + 6 * unit, y: -3 * unit)
            } else if scene == .asking {
                Text(verbatim: "!")
                    .font(.system(size: size * 0.7, weight: .black, design: .rounded))
                    .foregroundStyle(StatusTone.warning.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 5)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: CompactBattleLayout.fightWidth(height: height), height: size, alignment: .bottomLeading)
    }

    private func foe(_ session: AgentSession, scene: Scene, height: CGFloat) -> some View {
        let size = CompactBattleLayout.animalSize(height: height)
        return ZStack {
            switch scene {
            case .thinking:
                Campfire(burns: moves).scaleEffect(size / 34).transition(.opacity)
            case .levelUp:
                MovingSprite(key: size, motion: .cheer(size), moves: moves) {
                    Image(systemName: "star.fill")
                        .font(.system(size: size * 0.62))
                        .foregroundStyle(NotchQuestView.tint)
                }
                .transition(.scale.combined(with: .opacity))
            case .fighting, .asking:
                let foe = Foe.pick(for: session, isBoss: !session.helpers.isEmpty), art = foe.art
                let unit = CompactBattleLayout.unit(height: height, rows: art.rows.count, columns: art.width)
                let fights = moves && scene == .fighting
                ZStack(alignment: .bottom) {
                    Color.clear
                    MovingSprite(key: [AnyHashable("\(foe)"), unit], motion: .recoil(size, flies: foe.flies), moves: fights) {
                        PixelSprite(art: art, unit: unit)
                    }
                    MovingSprite(key: size, motion: .burst, moves: fights, isEffect: true) { PixelSprite(art: .sparks, unit: max(1, size / 20)) }
                        .offset(x: -CGFloat(art.width) * unit / 2 + 2, y: -size * 0.25)
                }
                .opacity(scene == .asking ? 0.55 : 1)
                .transition(.opacity)
            }
        }
        .frame(width: CompactBattleLayout.fightWidth(height: height), height: size)
    }

    // MARK: Words

    private func name(_ session: AgentSession, others: Int, height: CGFloat) -> some View {
        let extra = [session.level.map { "Lv.\($0)" }, session.helpers.isEmpty ? nil : "+\(session.helpers.count)"].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: session.title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(session.state == .askedForApproval ? StatusTone.warning.tint : session.source.lampTint)
                .truncationMode(.middle)
            if CompactBattleLayout.showsLevel(height: height), !extra.isEmpty || others > 0 {
                HStack(spacing: 4) {
                    Text(verbatim: extra.joined(separator: " "))
                    // The other projects at work.
                    if others > 0 { Label("\(others)", systemImage: "pawprint.fill").labelStyle(TightLabel()) }
                }
                .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))
            }
        }
        .lineLimit(1)
    }

    /// On one line, since a file name broken in two is hard to read. The weapon tells what kind of work it is.
    private func doing(_ session: AgentSession, scene: Scene) -> some View {
        let object = scene == .fighting && !session.isAwaitingHelpers ? session.activity?.object : nil
        return Text(verbatim: object ?? (scene == .levelUp ? "Lv.\(session.level ?? 1) ↑" : says(session, scene)))
            .foregroundStyle(scene == .asking ? StatusTone.warning.tint : scene == .levelUp ? NotchQuestView.tint : .white)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .truncationMode(.middle)
    }

    private func says(_ session: AgentSession, _ scene: Scene) -> String {
        if scene == .levelUp { return language.text("升級了") + " Lv.\(session.level ?? 1)" }
        // It fights, so it does not say that it thinks.
        if scene == .fighting, session.activity == nil, !session.isAwaitingHelpers { return language.text("工作中") }
        return controller.agentDoing(session)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.font(.system(size: 7))
            configuration.title
        }
    }
}
