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

    /// Points for each pixel, in half points so the art stays crisp. Its pixels stay near the size of
    /// the animal's, so a small monster does not tower over it.
    static func unit(height: CGFloat, rows: Int, columns: Int) -> CGFloat {
        let size = animalSize(height: height)
        let room = min((size - 1) / CGFloat(rows), fightWidth(height: height) / CGFloat(columns), size / 16)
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

    enum Scene: Equatable {
        case asking, won(QuestWin), thinking, fighting

        var win: QuestWin? { if case .won(let win) = self { win } else { nil } }
    }

    /// Whom the bar shows and what they are at. Someone who waits for an answer comes before a
    /// celebration, and a celebration before whoever still works.
    static func shown(_ sessions: some Collection<AgentSession>, wins: [QuestWin], thinks: (AgentSession) -> Bool) -> (session: AgentSession, scene: Scene)? {
        let working = CompactAgentButton.shown(sessions)
        if let working, working.state == .askedForApproval { return (working, .asking) }
        if let win = wins.last { return (win.session, .won(win)) }
        return working.map { ($0, thinks($0) ? .thinking : .fighting) }
    }

    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        let sessions = controller.agentSessions
        if let (shown, scene) = Self.shown(sessions.values, wins: controller.wins, thinks: controller.isThinking) {
            row { height in
                name(shown, others: sessions.count - (sessions[shown.id] == nil ? 0 : 1), height: height)
            } hero: { height in
                hero(shown, scene: scene, height: height)
            } foe: { height in
                foe(shown, scene: scene, height: height)
            } words: { _ in
                doing(shown, scene: scene)
            }
            .animation(moves ? .easeInOut(duration: 0.25) : nil, value: scene)
            .animation(moves ? .easeInOut(duration: 0.25) : nil, value: shown.id)
            .foregroundStyle(.white)
            .accessibilityElement()
            .accessibilityLabel([shown.source.fullName, shown.title, says(shown, scene)].joined(separator: " · "))
        } else {
            camp
        }
    }

    /// Nobody at work: the last to finish sleeps by a still fire, beside what the week came to.
    private var camp: some View {
        let last = controller.sleeper
        let log = controller.questLog.shown()
        let summary = log.map { language.format($0.isLast ? "上週完成 %d 輪" : "本週完成 %d 輪", $0.week.wins) }
            ?? language.text("休息中")
        return row { height in
            if let last {
                name(last, others: 0, height: height)
            } else {
                Text(language.text("營地")).font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(NotchQuestView.tint)
            }
        } hero: { height in
            QuestSprite(controller: controller, animal: last?.animal ?? "napBear", pose: .sleep,
                        size: CompactBattleLayout.animalSize(height: height), holdsStill: true)
        } foe: { height in
            Campfire(burns: false).scaleEffect(CompactBattleLayout.animalSize(height: height) / 34)
        } words: { height in
            Text(verbatim: summary)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(CompactBattleLayout.showsLevel(height: height) ? 2 : 1)
        }
        .foregroundStyle(.white)
        .accessibilityElement()
        .accessibilityLabel([last?.title ?? language.text("營地"), summary].joined(separator: " · "))
    }

    /// Words and a fighter on each side of the camera; the words go when there is no room for them.
    private func row(@ViewBuilder name: @escaping (CGFloat) -> some View, @ViewBuilder hero: @escaping (CGFloat) -> some View,
                     @ViewBuilder foe: @escaping (CGFloat) -> some View, @ViewBuilder words: @escaping (CGFloat) -> some View) -> some View {
        GeometryReader { geometry in
            let height = geometry.size.height, side = max(0, (geometry.size.width - controller.cameraWidth) / 2)
            let text = CompactBattleLayout.showsText(height: height) ? CompactBattleLayout.textWidth(side: side, height: height) : nil
            let margin = text == nil ? CompactBattleLayout.edge : 12
            let fight = CompactBattleLayout.fightWidth(height: height), size = CompactBattleLayout.animalSize(height: height)
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    if let text { name(height).frame(width: text, alignment: .leading) }
                    hero(height).frame(width: fight, height: size)
                }
                .padding(.leading, margin)
                .frame(width: side)
                Color.clear.frame(width: controller.cameraWidth)
                HStack(spacing: 0) {
                    foe(height).frame(width: fight, height: size)
                    if let text { words(height).padding(.leading, 5).frame(width: text, alignment: .leading) }
                }
                .padding(.trailing, margin)
                .frame(width: side)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var moves: Bool { controller.animatesAgents && !reduceMotion }

    // MARK: The fight

    private func hero(_ session: AgentSession, scene: Scene, height: CGFloat) -> some View {
        let size = CompactBattleLayout.animalSize(height: height)
        let unit = CompactBattleLayout.unit(height: height, rows: 18, columns: 1)
        let pose: NotchPetPose = scene == .asking ? .poke : scene.win != nil ? .celebrating : session.isAwaitingHelpers ? .sleep : .walk
        let strikes = scene == .fighting && !session.isAwaitingHelpers
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            MovingSprite(key: [AnyHashable(session.animal), "\(pose)"], motion: scene.win.map { .triumph(size, jump: size * 0.12, win: $0) } ?? .lunge(size),
                         moves: moves && (strikes || scene.win != nil)) {
                QuestSprite(controller: controller, animal: session.animal, pose: pose, size: size,
                            tint: scene == .asking ? StatusTone.warning.tint : nil, holdsStill: true)
            }
            if strikes || (scene.win?.foe != nil && moves) {
                let weapon = Weapon(session.activity?.kind)
                MovingSprite(key: [AnyHashable("\(weapon)"), unit], motion: scene.win.map { .lastSwing(size, jump: size * 0.12, win: $0) } ?? .swing(size), moves: moves) {
                    PixelSprite(art: weapon.art, unit: unit)
                }
                .offset(x: size + 3 * unit - CGFloat(weapon.art.width) * unit / 2, y: -4 * unit)
                .transition(.opacity)
            }
            if strikes {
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
    }

    private func foe(_ session: AgentSession, scene: Scene, height: CGFloat) -> some View {
        let size = CompactBattleLayout.animalSize(height: height)
        return ZStack {
            switch scene {
            case .thinking:
                Campfire(burns: moves).scaleEffect(size / 34).transition(.opacity)
            case .won(let win):
                ZStack(alignment: .bottom) {
                    Color.clear
                    if moves, let foe = win.foe {
                        FoeSprite(foe: foe, unit: CompactBattleLayout.unit(height: height, rows: foe.art.rows.count, columns: foe.art.width),
                                  reach: size * 0.5, back: size * 0.06, moves: true, win: win)
                    }
                }
                .overlay {
                    // It leaves a tick where the monster or the fire was, or a star for a new level.
                    MovingSprite(key: size, motion: .pop(after: win.foe == nil ? 0.3 : 0.95, win: win), moves: moves) {
                        Image(systemName: win.session.leveledUp ? "star.fill" : "checkmark")
                            .font(.system(size: size * (win.session.leveledUp ? 0.62 : 0.5), weight: .black))
                            .foregroundStyle(NotchQuestView.tint)
                    }
                }
                .transition(.opacity)
            case .fighting, .asking:
                let foe = Foe.pick(for: session), art = foe.art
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
        let level = scene.win != nil && session.leveledUp ? session.level.map { "Lv.\($0) ↑" } : nil
        return Text(verbatim: object ?? level ?? says(session, scene))
            .foregroundStyle(scene == .asking ? StatusTone.warning.tint : scene.win != nil ? NotchQuestView.tint : .white)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .truncationMode(.middle)
    }

    private func says(_ session: AgentSession, _ scene: Scene) -> String {
        if scene.win != nil {
            return [language.text("做完了"), session.leveledUp ? session.levelText(in: language) : nil].compactMap { $0 }.joined(separator: " · ")
        }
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
