import SwiftUI

/// The agents at work as animals on a quest at night. One on its own fights a monster; one with
/// subagents leads them against a boss; one that has not touched a tool yet thinks by the campfire;
/// one that waits for approval turns yellow and its request opens below the field; one that finishes
/// beats its monster and goes home, and the last of them recovers at the tent. It changes only on hook
/// events and when a celebration ends; between them only the animals, the monsters and the scenery
/// move, and only while the panel is in sight.
struct NotchQuestView: View {
    @ObservedObject var controller: NotchController
    private typealias HoverValue = State<String?>
    @HoverValue private var hovered: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Spelled out for the CI toolchain, like the other views with private state.
    init(controller: NotchController) { self.controller = controller }

    static let tint = Color(red: 1, green: 0.8, blue: 0.5)
    static let width: CGFloat = 600
    /// Requests shown at once; the next moves up when one is answered.
    static let requestLimit = 2
    private static let requestHeight: CGFloat = 66
    private static let cellHeight: CGFloat = 52
    /// Five rows of the grid; more of them scroll.
    private static let gridLimit: CGFloat = 5 * cellHeight
    private static let gridHeaderHeight: CGFloat = 32
    private static let hookNoteHeight: CGFloat = 30
    private static let hookRowHeight: CGFloat = 38
    private static let restingTitleHeight: CGFloat = 26
    private static let logHeight: CGFloat = 50
    /// The projects the log names; its title counts them all.
    private static let logLimit = 3

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var moves: Bool { controller.animatesAgents && !reduceMotion }

    // MARK: Size

    @MainActor
    static func layout(_ controller: NotchController) -> QuestLayout {
        let winners = celebrated(controller)
        let thinking = winners.filter { $0.foe == nil }.map(\.session) + controller.agentSessions.values.filter(controller.isThinking)
        return QuestLayout(sessions: controller.agentSessions.values, winners: winners.map(\.session), width: controller.agentsPageWidth,
                           thinking: Set(thinking.filter { !$0.beganInField }.map(\.id)))
    }

    /// The wins the field shows. A page too narrow for the field has nowhere to fight.
    @MainActor
    private static func celebrated(_ controller: NotchController) -> [QuestWin] {
        controller.agentsPageWidth < QuestLayout.minimumWidth ? [] : controller.wins
    }

    @MainActor
    private static func showsGrid(_ controller: NotchController) -> Bool {
        !controller.agentSessions.isEmpty &&
            (controller.showsAllAgents || controller.agentsPageWidth < QuestLayout.minimumWidth)
    }

    private static func columns(_ width: CGFloat) -> Int { max(1, Int((width - 32) / 180)) }

    @MainActor
    static func contentHeight(_ controller: NotchController) -> CGFloat {
        let count = controller.agentSessions.count
        guard count > 0 else {
            let log = controller.questLog.shown()
            return layout(controller).height + restingTitleHeight + weekHeight(log?.week)
                + CGFloat(controller.hookSourcesToMention().count) * hookRowHeight + 6
        }
        let requests = CGFloat(min(requestLimit, self.requests(controller).count))
        let columns = columns(controller.agentsPageWidth)
        let main = showsGrid(controller)
            ? gridHeaderHeight + min(gridLimit, CGFloat((count + columns - 1) / columns) * cellHeight) + 10
            : layout(controller).height
        return main + (controller.showsQuestLog ? weekHeight(controller.questLog.shown()?.week) : 0)
            + (requests > 0 ? requests * requestHeight + 8 : 0) + (staleHookSource(controller) == nil ? 0 : hookNoteHeight)
    }

    private static func weekHeight(_ week: QuestLog.Week?) -> CGFloat {
        week.map { logHeight + ($0.time == nil ? 0 : QuestStatsView.height) } ?? 0
    }

    /// The requests the notch can answer, in the order their sessions began.
    @MainActor
    static func requests(_ controller: NotchController) -> [(session: AgentSession, pending: PendingApproval)] {
        QuestLayout.ordered(controller.agentSessions.values).compactMap { session in
            guard session.state == .askedForApproval, let pending = controller.pendingApprovals[session.id] else { return nil }
            return (session, pending)
        }
    }

    /// An agent at work whose hooks an earlier version wrote, so its steps never arrive.
    @MainActor
    private static func staleHookSource(_ controller: NotchController) -> NotchNotice.Source? {
        NotchNotice.Source.allCases.first { source in
            controller.hookStates[source] == .outdated && controller.agentSessions.values.contains { $0.source == source }
        }
    }

    var body: some View {
        let layout = Self.layout(controller)
        let grid = Self.showsGrid(controller)
        VStack(spacing: 0) {
            if grid {
                everyone
            } else {
                // Drawn again when someone arrives or leaves; the walking itself needs no drawing.
                TimelineView(.moments(Self.turningPoints(controller, layout, moves: moves))) { context in
                    field(layout, now: max(context.date, .now))
                }
            }
            if controller.agentSessions.isEmpty {
                resting
            } else {
                if controller.showsQuestLog {
                    TimelineView(.everyMinute) { context in
                        let now = max(context.date, .now)
                        VStack(spacing: 0) { if let log = controller.questLog.shown(at: now) { week(log, now: now) } }
                    }
                    .padding(.horizontal, 16)
                }
                requestStrips(layout)
                if let source = Self.staleHookSource(controller) { hookNote(source) }
            }
        }
        .frame(width: controller.agentsPageWidth)
        // The grass fills the panel while its height still follows the page.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(alignment: .top) {
            QuestScene(showsField: !grid, event: controller.questEvent).equatable()
                .overlay(alignment: .top) {
                    if !grid { QuestScenery(width: layout.width, event: controller.questEvent, moves: moves) }
                }
        }
        .foregroundStyle(.white)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.refreshHookStates()
        }
    }

    // MARK: The field

    /// When someone reaches its place, turns for home, or takes the bed.
    @MainActor
    static func turningPoints(_ controller: NotchController, _ layout: QuestLayout, moves: Bool) -> [Date] {
        guard moves else { return [] }
        let arrivals = layout.places.compactMap { place in controller.agentSessions[place.id]?.walk(to: place.spot)?.ends }
        return (arrivals + celebrated(controller).flatMap { [$0.turns, $0.home] }).sorted()
    }

    private func field(_ layout: QuestLayout, now: Date) -> some View {
        let sessions = controller.agentSessions, wins = Self.celebrated(controller)
        // While nothing moves, the winners stand in the field and the bed stays as it was. One the page
        // has no room for cannot be seen coming home either.
        let bed = QuestBed(rested: controller.sleeper, wins: moves ? wins.filter { win in layout.places.contains { $0.id == win.id } } : [])
        return ZStack(alignment: .topLeading) {
            Color.clear
            // Once the last celebration is over, whoever finished lately can be gone back to.
            if sessions.isEmpty, wins.isEmpty {
                TimelineView(.everyMinute) { context in finished(width: layout.width, now: max(context.date, .now)) }
            }
            // At work or celebrating it is one view, so whoever wins or is called back has no double fading beside it.
            ForEach(layout.places) { place in
                let session = sessions[place.id], win = session == nil ? wins.first { $0.id == place.id } : nil
                if let shown = session ?? win?.session { shadows(shown, win: win, at: (moves ? win?.leftFrom : nil) ?? place, now: now) }
            }
            let holder = bed.holder(at: now)
            Group { sleeper(holder, wins: wins) }.animation(moves ? .easeInOut(duration: 0.2) : nil, value: holder?.id)
            // Whoever stands further away is drawn first.
            ForEach(layout.places.sorted { $0.y < $1.y }) { place in
                let session = sessions[place.id], win = session == nil ? wins.first { $0.id == place.id } : nil
                if let shown = session ?? win?.session {
                    fighter(shown, win: win, until: win.map(bed.goesIn) ?? .distantFuture, at: (moves ? win?.leftFrom : nil) ?? place, layout, now: now)
                }
            }
            // The way to the field and back goes round behind the fire.
            Campfire(burns: moves).position(x: QuestLayout.fire.x, y: QuestLayout.fire.y - 16)
            // Over everyone, so no neighbour covers what it says.
            ForEach(layout.places) { place in
                if let session = sessions[place.id] {
                    if isHere(session, at: place, now) { bubble(session, at: place, layout) }
                } else if let win = wins.first(where: { $0.id == place.id }), hovered == win.id, isHere(win.session, win: win, at: place, now) {
                    speech(controller.describe(win), x: place.x, y: place.y - place.size, layout)
                }
            }
            HStack(spacing: 6) {
                // Beside another button it is only an icon, clear of the sign over whoever asks.
                if !sessions.isEmpty { logPill(isShort: layout.hidden > 0) }
                if layout.hidden > 0 {
                    pill(language.format("還有 %d 個 Agent", layout.hidden)) { controller.showsAllAgents = true }
                }
            }
            .padding(.leading, 14)
            .padding(.top, 4)
        }
        .frame(width: layout.width, height: layout.height)
        .animation(moves ? .easeInOut(duration: 0.5) : nil, value: layout)
        .animation(moves ? .easeInOut(duration: 0.3) : nil, value: wins.isEmpty)
        .animation(moves ? .easeInOut(duration: 0.3) : nil, value: (sessions.values + wins.map(\.session)).reduce(0) { $0 + $1.shortcuts })
    }

    /// Whether its place is where it is now. On the way there and back, its name and what it says would
    /// float over empty grass.
    private func isHere(_ session: AgentSession, win: QuestWin? = nil, at place: QuestLayout.Place, _ now: Date) -> Bool {
        guard moves else { return true }
        if let win { return now < win.turns }
        return session.walk(to: place.spot).map { now >= $0.ends } ?? true
    }

    private func foe(of session: AgentSession, win: QuestWin?) -> Foe? {
        if let win { return win.foe }
        return controller.foe(of: session)
    }

    /// Below everyone, so nobody's shadow falls on another.
    private func shadows(_ session: AgentSession, win: QuestWin? = nil, at place: QuestLayout.Place, now: Date) -> some View {
        let walk = win == nil ? session.walk(to: place.spot) : nil, walks = walk.map { now < $0.ends } ?? false
        return Group {
            shadow(place.size * 0.85, motion: win.map { .shadow(from: place.spot, win: $0) } ?? .still, entrance: walk.map { .arrive($0, hop: 0) })
                .position(x: place.x, y: place.y - 1)
            if foe(of: session, win: win) != nil {
                shadow(place.role == .party ? 50 : place.size * 0.75, motion: win.map(SpriteMotion.shadowFades) ?? .still, entrance: walk.map(SpriteMotion.appear))
                    .position(x: place.foeX, y: place.y - 1)
            }
        }
        // As for the animal itself: the walk already goes to the new place.
        .transaction { if walks { $0.animation = nil } }
        .id(session.shortcuts)
    }

    private func shadow(_ width: CGFloat, motion: SpriteMotion, entrance: SpriteMotion?) -> some View {
        MovingSprite(key: width, motion: motion, entrance: entrance, moves: moves) {
            Ellipse().fill(.black.opacity(0.32)).frame(width: width, height: 8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// `until` is when a winner goes into the tent.
    private func fighter(_ session: AgentSession, win: QuestWin? = nil, until: Date = .distantFuture, at place: QuestLayout.Place,
                         _ layout: QuestLayout, now: Date) -> some View {
        let isAsking = session.state == .askedForApproval
        let fights = moves && !isAsking
        let arrival = win == nil ? session.walk(to: place.spot) : nil
        let walks = arrival.map { now < $0.ends } ?? false, isHere = isHere(session, win: win, at: place, now)
        let helpers = Array(session.helpers.prefix(QuestLayout.helperLimit).enumerated())
        let foe = foe(of: session, win: win)
        return ZStack(alignment: .topLeading) {
            // Whoever still thinks out here has no monster before it yet.
            Group {
                if let foe {
                    Duel(foe: foe, weapon: place.role == .party ? nil : Weapon(session.activity?.kind),
                         isBack: place.isBack, foeOffset: place.foeX - place.x, fights: fights, arrival: arrival, win: win)
                        .frame(width: 170, height: 64)
                        .position(x: place.x + 85, y: place.y - 32)
                }
            }
            .animation(moves && !walks ? .easeInOut(duration: 0.3) : nil, value: foe)
            if place.role == .party {
                ForEach(helpers.sorted { QuestLayout.helper(place, $0.offset).y < QuestLayout.helper(place, $1.offset).y },
                        id: \.element.id) { index, helper in
                    let spot = QuestLayout.helper(place, index)
                    // Each strikes a moment after the one before it.
                    standing(QuestAnimal.pick(for: helper.id, taken: [session.animal]), pose: win == nil ? Self.pose(helper.activity) : .celebrating,
                             size: QuestLayout.helperSize,
                             motion: win.map { .triumph(QuestLayout.helperSize, jump: 10, from: QuestSpot(point: spot, size: QuestLayout.helperSize), until: $0.home, win: $0) }
                                 ?? .lunge(QuestLayout.helperSize).delayed(by: 0.1 + 0.11 * Double(index)))
                        .contentShape(Rectangle())
                        .onHover { hover($0, session.id + "/" + helper.id) }
                        .accessibilityElement()
                        .accessibilityLabel(says(helper))
                        .position(x: spot.x, y: spot.y - QuestLayout.helperSize / 2)
                }
            }
            Button { controller.switchToAgent(appID: session.appID, tty: session.tty) } label: {
                Group {
                    if let win {
                        standing(session.animal, pose: .celebrating, size: place.size,
                                 motion: .triumph(place.size, jump: place.size * 0.34, from: place.spot, until: until, win: win))
                    } else if isAsking || session.isAwaitingHelpers {
                        animal(session, size: place.size)
                    } else {
                        standing(session.animal, pose: Self.pose(session), size: place.size,
                                 motion: foe == nil ? .breathing : .lunge(place.size), entrance: arrival.map { .arrive($0) })
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .onHover { hover($0, session.id) }
            .modifier(AgentDescription(controller: controller, session: session, win: win))
            .allowsHitTesting(isHere)
            // The pointer may stay where the animal was.
            .onChange(of: isHere) { if !isHere { hover(false, session.id) } }
            .position(x: place.x, y: place.y - place.size / 2)
            if isAsking {
                Text(verbatim: "!")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(StatusTone.warning.tint)
                    .position(x: place.x, y: place.y - place.size - 8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else if win == nil, isHere, session.activity?.kind == .message, place.role == .solo {
                plane.position(x: place.x + place.size / 2 + 4, y: place.y - place.size - 4)
            }
            // At its feet, where no name of the row behind reaches. The turn is over once it celebrates.
            if win == nil, let left = controller.contextLeft[session.id] {
                StaminaBar(left: left, moves: moves)
                    .opacity(isHere ? 1 : 0)
                    .position(x: place.x, y: place.y + 2)
                    .allowsHitTesting(false)
            }
            name(session, win: win, detail: win == nil ? detail(session, at: place) : detail(session, won: true))
                .frame(maxWidth: place.room)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isHere ? 1 : 0)
                // Setting out, it is gone at once: its new place is somewhere else.
                .animation(moves && (isHere || win != nil) ? .easeInOut(duration: 0.2) : nil, value: isHere)
                .position(x: place.middle, y: place.y + (place.role == .party ? 17 : 12))
                .onTapGesture { controller.switchToAgent(appID: session.appID, tty: session.tty) }
                .allowsHitTesting(isHere)
                .accessibilityHidden(true)
        }
        .frame(width: layout.width, height: layout.height)
        // The walk already goes to the new place; sliding there as well would go twice as far.
        .transaction { if walks { $0.animation = nil } }
        // It jumps for joy at once instead of fading from one pose into the other.
        .transaction(value: win == nil) { $0.animation = nil }
        .id(session.shortcuts)
    }

    private func detail(_ session: AgentSession, at place: QuestLayout.Place) -> String? {
        if place.role == .party { return language.format("%d 隻一起做", session.helpers.count + 1) }
        if !session.helpers.isEmpty { return "+\(session.helpers.count)" }
        return session.level.map { "Lv.\($0)" }
    }

    private func detail(_ session: AgentSession, won: Bool) -> String? {
        session.level.map { session.leveledUp ? "Lv.\($0) ↑" : "Lv.\($0)" }
    }

    /// The paper plane beside whoever is writing to another agent. The hook names a conversation,
    /// not a session on the field, so the plane flies off without a destination.
    private var plane: some View {
        MovingSprite(key: 0, motion: .fly, moves: moves) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<3) { Circle().fill(.white.opacity(0.3 + 0.2 * Double($0))).frame(width: 2, height: 2).padding(.bottom, CGFloat($0) * 4) }
                Image(systemName: "paperplane.fill").font(.system(size: 12)).padding(.bottom, 10)
            }
            .foregroundStyle(.white)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// An animal moved as a whole. Its own frames wait, since two motions at once only jitter.
    private func standing(_ animal: String, pose: NotchPetPose, size: CGFloat, motion: SpriteMotion, entrance: SpriteMotion? = nil) -> some View {
        MovingSprite(key: [AnyHashable(animal), pose, size], motion: motion, entrance: entrance, moves: moves) {
            QuestSprite(controller: controller, animal: animal, pose: pose, size: size, holdsStill: true)
        }
        .frame(width: size, height: size)
    }

    private func animal(_ session: AgentSession, size: CGFloat) -> some View {
        QuestSprite(controller: controller, animal: session.animal, pose: Self.pose(session), size: size,
                        tint: session.state == .askedForApproval ? StatusTone.warning.tint : nil)
    }

    private func name(_ session: AgentSession, win: QuestWin? = nil, detail: String?) -> some View {
        let asking = session.state == .askedForApproval
        return HStack(spacing: 5) {
            Image(systemName: win == nil ? session.symbol : "checkmark.circle.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(asking ? StatusTone.warning.tint : session.source.lampTint)
            Text(verbatim: controller.name(of: session))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(asking ? StatusTone.warning.tint : .white)
                .truncationMode(controller.topics[session.id] == nil ? .middle : .tail)
            if let detail {
                Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).fixedSize()
            }
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.8), radius: 2)
    }

    /// In a party the last to move says what it does; elsewhere only the one under the pointer. A
    /// thinker shows three dots.
    @ViewBuilder
    private func bubble(_ session: AgentSession, at place: QuestLayout.Place, _ layout: QuestLayout) -> some View {
        let shown = Array(session.helpers.prefix(QuestLayout.helperLimit))
        let top = place.y - place.size
        if place.role == .party {
            let pointed = shown.firstIndex { session.id + "/" + $0.id == hovered }
            let speaker = pointed ?? (hovered == session.id ? nil : shown.firstIndex { $0.id == session.lastMover })
            let doing = speaker.map { shown[$0].activity != nil } ?? (session.activity != nil || session.isAwaitingHelpers)
            if pointed != nil || hovered == session.id || (doing && !layout.hasBackRow && session.state == .working) {
                speech(speaker.map { says(shown[$0]) } ?? says(session, timed: hovered == session.id),
                       x: speaker.map { QuestLayout.helper(place, $0).x } ?? place.x, y: top, layout)
            }
        } else if hovered == session.id {
            speech(says(session, timed: true), x: place.x, y: top, layout)
        } else if place.role == .thinker {
            speech("• • •", x: place.x, y: top, room: 50, layout)
        }
    }

    private func speech(_ text: String, x: CGFloat, y: CGFloat, room: CGFloat = 300, _ layout: QuestLayout) -> some View {
        let paper = Color(red: 1, green: 0.97, blue: 0.9)
        return Color.clear
            .frame(width: 0, height: 0)
            .overlay(alignment: .bottom) {
                Rectangle().fill(paper).frame(width: 5, height: 5)
            }
            .overlay(alignment: .bottom) {
                Text(verbatim: text)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 7)
                    .frame(height: 20)
                    .background(paper, in: RoundedRectangle(cornerRadius: 6))
                    .frame(width: room, alignment: .center)
                    // Near an edge the bubble slides in and its tail stays over the animal.
                    .offset(x: min(max(x, room / 2 + 10), layout.width - room / 2 - 10) - x, y: -4)
            }
            .position(x: x, y: max(26, y))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Whoever has the bed, with its new level floating over the tent. A winner is drawn where it walks,
    /// so only one that slept there before is asleep.
    @ViewBuilder
    private func sleeper(_ holder: QuestBed.Stay?, wins: [QuestWin]) -> some View {
        let win = wins.first { $0.id == holder?.id }, last = win == nil ? holder?.session : nil
        // With nobody at work and nobody to rest, the house bear keeps the camp.
        if let animal = last?.animal ?? (controller.agentSessions.isEmpty && controller.wins.isEmpty ? "napBear" : nil) {
            let title = last.map(restTitle) ?? ""
            Button { controller.switchToAgent(appID: last?.appID, tty: last?.tty) } label: {
                QuestSprite(controller: controller, animal: animal, pose: .sleep, size: QuestLayout.bedSize).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .allowsHitTesting(last != nil)
            .help(title)
            .accessibilityLabel(title)
            .accessibilityHidden(last == nil)
            .position(x: QuestLayout.bed.x, y: QuestLayout.bed.y - 15)
            if last != nil {
                Healing(rises: moves).position(x: QuestLayout.bed.x + 2, y: QuestLayout.bed.y - 40)
            }
        }
        if let holder, holder.session.leveledUp, let level = holder.session.level {
            levelMark(level, win: win).id(holder.id)
        }
    }

    /// Whoever finished lately: the last one's name goes under the bed it has, the others sit beside the fire.
    private func finished(width: CGFloat, now: Date) -> some View {
        let agents = Array(controller.finishedAgents(now: now).reversed())
        let spots = QuestLayout.rests(width: width, count: agents.count - 1)
        return ZStack(alignment: .topLeading) {
            Color.clear
            if let last = agents.first {
                restName(last, now: now)
                    .frame(width: 80)
                    .position(x: 44, y: QuestLayout.bed.y + 20)
                    .accessibilityHidden(true)
            }
            ForEach(Array(zip(agents.dropFirst(), spots)), id: \.0.id) { agent, spot in
                let title = restTitle(agent)
                Button { controller.switchToAgent(appID: agent.appID, tty: agent.tty) } label: {
                    VStack(spacing: 3) {
                        QuestSprite(controller: controller, animal: agent.animal, pose: .idle, size: QuestLayout.animalSize)
                            .background(alignment: .bottom) {
                                Ellipse().fill(.black.opacity(0.32)).frame(width: QuestLayout.animalSize * 0.85, height: 8).offset(y: 3)
                            }
                        restName(agent, now: now)
                    }
                    .frame(width: QuestLayout.restRoom(width: width) - 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .allowsHitTesting(agent.appID != nil)
                .help(title)
                .accessibilityLabel(title)
                // The animal stands on the spot, with its name below.
                .position(x: spot.x, y: spot.y - 6)
            }
        }
    }

    private func restName(_ session: AgentSession, now: Date) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: controller.name(of: session))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .truncationMode(controller.topics[session.id] == nil ? .middle : .tail)
            HStack(spacing: 0) {
                // Beside a topic the folder gives way first, not the time.
                if controller.topics[session.id] != nil {
                    Text(verbatim: session.title).truncationMode(.middle)
                    Text(verbatim: " · ").fixedSize()
                }
                Text(verbatim: ago(session.lastEvent, now: now)).fixedSize()
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.75))
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.8), radius: 2)
    }

    private func ago(_ date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return language.text("剛剛") }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }

    private func restTitle(_ session: AgentSession) -> String {
        [controller.topics[session.id], session.title, language.text("做完了，在休息"), controller.contextWords(session.id), session.levelText(in: language), controller.levelProgress(of: session.project)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func levelMark(_ level: Int, win: QuestWin?) -> some View {
        ZStack {
            MovingSprite(key: level, motion: win.map { .pop(after: QuestWin.arrives, win: $0) } ?? .bob, moves: moves) {
                Text(verbatim: "Lv.\(level) ↑")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(Self.tint)
                    .fixedSize()
                    .padding(3)
                    .shadow(color: .black, radius: 1)
            }
            .position(x: QuestLayout.bed.x + 76, y: QuestLayout.bed.y - 58)
            ForEach(Self.sparks.indices, id: \.self) { index in
                MovingSprite(key: index, motion: win.map { .pop(after: QuestWin.arrives + 0.12 * Double(index), win: $0) }
                                ?? .glint.delayed(by: 0.4 * Double(index)), moves: moves, isEffect: true) {
                    PixelSprite(art: .star, unit: 1)
                }
                .position(x: QuestLayout.bed.x + Self.sparks[index].x, y: QuestLayout.bed.y + Self.sparks[index].y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Around whoever just levelled up, from the bed.
    private static let sparks = [CGPoint(x: -20, y: -34), CGPoint(x: 26, y: -40), CGPoint(x: -4, y: -50), CGPoint(x: 34, y: -16), CGPoint(x: -28, y: -14)]

    private func hover(_ inside: Bool, _ id: String) {
        if inside { hovered = id } else if hovered == id { hovered = nil }
    }

    // MARK: What they say

    /// The pose tells work from looking around, so the picture says something the icon does not.
    private static func pose(_ session: AgentSession) -> NotchPetPose {
        if session.state == .askedForApproval { return .poke }
        return session.isAwaitingHelpers ? .sleep : pose(session.activity)
    }

    private static func pose(_ activity: AgentActivity?) -> NotchPetPose {
        switch activity?.kind {
        case .run, .edit: .run
        case .delegate, .message: .mail
        default: .walk
        }
    }

    private func says(_ session: AgentSession, timed: Bool) -> String {
        let doing = controller.agentDoing(session)
        guard timed else { return doing }
        return [controller.topics[session.id].map { _ in session.title }, doing, AgentSession.elapsed(since: session.started, now: .now, language: language),
                controller.contextWords(session.id), controller.levelProgress(of: session.project)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func says(_ helper: AgentHelper) -> String {
        let name = helper.name ?? language.text("子代理")
        return helper.activity.map { name + " · " + language.format($0.kind.format, $0.object) } ?? name
    }

    // MARK: Everyone

    private var everyone: some View {
        let columns = Self.columns(controller.agentsPageWidth)
        return VStack(spacing: 0) {
            HStack {
                Text(language.format("%d 個 Agent 在工作", controller.agentSessions.count))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer()
                logPill()
                if controller.showsAllAgents, controller.agentsPageWidth >= QuestLayout.minimumWidth {
                    pill(language.text("回到冒險")) { controller.showsAllAgents = false }
                }
            }
            .frame(height: Self.gridHeaderHeight)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 0) {
                    ForEach(QuestLayout.ordered(controller.agentSessions.values)) { session in
                        Button { controller.switchToAgent(appID: session.appID, tty: session.tty) } label: {
                            HStack(spacing: 8) {
                                animal(session, size: 40)
                                    .overlay(alignment: .bottom) {
                                        if let left = controller.contextLeft[session.id] { StaminaBar(left: left, moves: moves) }
                                    }
                                VStack(alignment: .leading, spacing: 1) {
                                    name(session, detail: session.helpers.isEmpty ? nil : "+\(session.helpers.count)")
                                    Text(verbatim: controller.agentDoing(session))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.75))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 6)
                            .frame(height: Self.cellHeight - 6)
                            .hoverHighlight(RoundedRectangle(cornerRadius: 10), resting: 0.05, hover: 0.08)
                        }
                        .buttonStyle(.press)
                        .modifier(AgentDescription(controller: controller, session: session))
                        .frame(height: Self.cellHeight)
                    }
                }
            }
            .frame(maxHeight: Self.gridLimit)
            .fixedSize(horizontal: false, vertical: controller.agentSessions.count <= columns * 5)
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 16)
    }

    // MARK: Requests

    private func requestStrips(_ layout: QuestLayout) -> some View {
        let requests = Self.requests(controller)
        let shown = requests.prefix(Self.requestLimit)
        // When a strip or what is above it changes, what is under the pointer changed too.
        let positions = ["\(Self.contentHeight(controller))"] + shown.map { "\($0.pending.connection)" }
        return VStack(spacing: 0) {
            ForEach(shown, id: \.pending.connection) { session, pending in
                AgentRequest(project: session.title, request: pending.request, language: language, layout: positions) { allow in
                    controller.answerApproval(session: session.id, allow: allow)
                } review: {
                    controller.reviewApproval(session: session.id)
                }
                .padding(.horizontal, 12)
                .frame(height: Self.requestHeight - 6)
                .background(Color(red: 0.09, green: 0.08, blue: 0.05), in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(StatusTone.warning.cardBorder).allowsHitTesting(false)
                }
                .frame(height: Self.requestHeight, alignment: .top)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, shown.isEmpty ? 0 : 8)
    }

    // MARK: Hooks

    private func openSettings() {
        controller.settingsCategory = .aiUsage
        controller.showSettings()
    }

    private func hookNote(_ source: NotchNotice.Source) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(StatusTone.warning.tint)
            Text(verbatim: source.fullName + " · " + language.text("hook 需要更新，看不到完整動作"))
                .foregroundStyle(.white.opacity(0.8))
            Spacer(minLength: 4)
            pill(language.text("更新 hook"), action: openSettings)
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .padding(.horizontal, 20)
        .frame(height: Self.hookNoteHeight, alignment: .top)
    }

    private func pill(_ title: String?, icon: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                if let title { Text(verbatim: title) }
                if let symbol { Image(systemName: symbol).font(.system(size: 8, weight: .bold)).accessibilityHidden(true) }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Self.tint)
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(.black.opacity(0.45), in: Capsule())
            .hoverHighlight(Capsule(), tint: Self.tint, resting: 0.14, hover: 0.12)
        }
        .buttonStyle(.press)
    }

    /// Nobody at work: what the week came to, and any hooks that need a hand. Hooks count rather than
    /// the notification switches, since sessions arrive with those off too.
    private var resting: some View {
        TimelineView(.everyMinute) { context in rest(now: max(context.date, .now)) }
    }

    private func rest(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let log = controller.questLog.shown(at: now)
            HStack {
                Text(language.text("目前沒有 Agent 在工作"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer(minLength: 8)
                if let log {
                    Text(verbatim: total(log))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Self.tint)
                }
            }
            .lineLimit(1)
            .frame(height: Self.restingTitleHeight, alignment: .top)
            if let log { week(log, now: now) }
            ForEach(controller.hookSourcesToMention(), id: \.self) { source in
                let state = controller.hookStates[source] ?? .notInstalled
                HStack(spacing: 8) {
                    Image(systemName: source.icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(source.lampTint)
                        .frame(width: 18)
                    Text(verbatim: source.fullName).font(.system(size: 12, weight: .semibold, design: .rounded))
                    Text(verbatim: controller.hookCaption(for: source, state: state, now: now))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer(minLength: 4)
                    if state != .installed {
                        pill(language.text(state == .outdated ? "更新 hook" : "設定 hook"), action: openSettings)
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: Self.hookRowHeight - 5)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                .frame(height: Self.hookRowHeight, alignment: .top)
                .accessibilityElement(children: .contain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    /// Opens and closes the log while agents work. Nothing to open, no button.
    @ViewBuilder
    private func logPill(isShort: Bool = false) -> some View {
        if let log = controller.questLog.shown() {
            pill(isShort ? nil : total(log), icon: isShort ? "book.closed.fill" : nil,
                 symbol: controller.showsQuestLog ? "chevron.up" : "chevron.down") {
                controller.showsQuestLog.toggle()
            }
            .help(isShort ? total(log) : "")
            .accessibilityLabel(total(log))
            .accessibilityValue(language.text(controller.showsQuestLog ? "已展開" : "已收合"))
        }
    }

    private func total(_ log: (week: QuestLog.Week, isLast: Bool)) -> String {
        language.format(log.isLast ? "上週完成 %d 輪" : "本週完成 %d 輪", log.week.wins)
    }

    @ViewBuilder
    private func week(_ log: (week: QuestLog.Week, isLast: Bool), now: Date) -> some View {
        if let time = log.week.time {
            QuestStatsView(week: log.week, time: time, isLast: log.isLast, now: now, language: language)
        }
        self.log(log.week)
    }

    private func log(_ week: QuestLog.Week) -> some View {
        HStack(spacing: 8) {
            ForEach(week.ranked.prefix(Self.logLimit), id: \.name) { name, entry in
                card(name, entry)
            }
        }
        .frame(height: Self.logHeight, alignment: .top)
    }

    /// The bar along the bottom is the way from this level to the next, counted in finished turns.
    private func card(_ name: String, _ entry: QuestLog.Entry) -> some View {
        let turns = language.format("%d 輪", entry.wins), worked = entry.time?.workText(in: language)
        let level = { (text: String) in
            Text(verbatim: text).foregroundStyle(entry.level > entry.from ? Self.tint : .white.opacity(0.75))
        }
        let levels = level(entry.level > entry.from ? "Lv.\(entry.from) → \(entry.level)" : "Lv.\(entry.level)")
        let progress = controller.levelProgress(of: name) ?? "", shortProgress = controller.levelProgress(of: name, isShort: true) ?? ""
        let words = [name, turns, worked.map { language.format("工作 %@", $0) }, "Lv.\(entry.level)", progress]
            .compactMap { $0 }.joined(separator: " · ")
        let share = QuestLevel.share(wins: controller.finishedTurns(of: name) ?? 0)
        // On a narrow page the name needs its whole line, and the turns go beside the level if they fit.
        let isWide = controller.agentsPageWidth >= 540
        let title = Text(verbatim: name).font(.system(size: 12, weight: .semibold, design: .rounded))
        // The bar shows the way to the next level too, so its words make room for the time.
        let notes = isWide ? (worked.map { [$0 + " · " + progress, $0 + " · " + shortProgress, $0] } ?? []) + [progress, shortProgress] : [turns]
        return HStack(spacing: 8) {
            QuestSprite(controller: controller, animal: entry.animal, pose: .walk, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                // A long name keeps its line to itself.
                ViewThatFits(in: .horizontal) {
                    if isWide {
                        HStack(spacing: 6) {
                            title
                            Spacer(minLength: 0)
                            Text(verbatim: turns).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    title.truncationMode(.middle)
                }
                ViewThatFits(in: .horizontal) {
                    ForEach(notes, id: \.self) { note in
                        HStack(spacing: 0) {
                            levels
                            Spacer(minLength: 6)
                            Text(verbatim: note).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    levels
                    // Never cut short, or the new level is what goes missing.
                    level("Lv.\(entry.level)")
                }
                .font(.system(size: 11).monospacedDigit())
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.logHeight - 6)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .bottom) {
            GeometryReader { geometry in
                Capsule().fill(.white.opacity(0.14))
                Capsule().fill(Self.tint).frame(width: max(share > 0 ? 3 : 0, geometry.size.width * share))
            }
            .frame(height: 3)
            .padding(.horizontal, 10)
            .padding(.bottom, 5)
        }
        .help(words)
        .accessibilityElement()
        .accessibilityLabel(words)
    }
}

/// How much room the conversation has left, at the animal's feet. It fills again once Claude Code
/// has compacted the conversation, and turns yellow and red where a quota does.
private struct StaminaBar: View {
    static let width: CGFloat = 38
    let left: Int
    let moves: Bool

    var body: some View {
        // The empty part is light, so how much is gone shows on the dark grass too.
        Rectangle()
            .fill(Color(white: 0.42))
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(StatusTone.codex(Double(100 - left)).tint)
                    .frame(width: max(2, (Self.width - 2) * CGFloat(left) / 100))
            }
            .padding(1)
            .background(.black, in: RoundedRectangle(cornerRadius: 1.5))
            .frame(width: Self.width, height: 6)
            .animation(moves ? .easeOut(duration: 0.4) : nil, value: left)
            .accessibilityHidden(true)
    }
}

/// Reads an agent out in full, since the field shows only its name and an icon.
private struct AgentDescription: ViewModifier {
    @ObservedObject var controller: NotchController
    let session: AgentSession
    var win: QuestWin?

    func body(content: Content) -> some View {
        let language = controller.settingsLanguage
        let app = AgentApp.running(session.appID)
        content
            .accessibilityLabel(controller.describe(session, won: win != nil))
            .accessibilityHint(app.map { language.format("切換到 %@", $0.localizedName ?? $0.bundleIdentifier ?? "") } ?? "")
    }
}

extension NotchPetPose {
    /// How an animal looks while it celebrates, on the page and in the collapsed bar.
    static let celebrating = Self.cheer
}

/// A pet standing on something, in its own coat.
struct QuestSprite: View {
    @ObservedObject var controller: NotchController
    let animal: String
    let pose: NotchPetPose
    let size: CGFloat
    var tint: Color?
    /// Still and in the middle of its frame, for the collapsed circle, instead of standing in the scene.
    var isBadge = false
    /// Still, but standing: the collapsed bar moves it with each blow instead.
    var holdsStill = false

    var body: some View {
        Group {
            if let pet = controller.petCatalog.pets.first(where: { $0.id == animal }) {
                PetArtwork(pet: pet, pose: standing(pet), animates: !isBadge && !holdsStill && controller.animatesAgents,
                           tint: tint ?? Self.coat(animal), stands: !isBadge, isColored: !isBadge && tint == nil)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Whoever holds still stands: the first frame of a run is a crouch before the leap.
    private func standing(_ pet: NotchPetDefinition) -> NotchPetPose {
        pet.motion(pose) == nil || (holdsStill && pose == .run) ? .walk : pose
    }

    private static func coat(_ animal: String) -> Color {
        switch animal {
        case "chubbyCat": Color(red: 1, green: 0.87, blue: 0.78)
        case "campFox": Color(red: 1, green: 0.62, blue: 0.38)
        case "napBear": Color(red: 0.8, green: 0.62, blue: 0.5)
        case "waddlePenguin": Color(red: 0.7, green: 0.92, blue: 0.98)
        case "pondFrog": Color(red: 0.6, green: 0.88, blue: 0.54)
        case "nightOwl": Color(red: 0.84, green: 0.74, blue: 0.98)
        case "meadowRabbit": Color(red: 0.98, green: 0.82, blue: 0.86)
        case "roundHedgehog": Color(red: 0.9, green: 0.77, blue: 0.58)
        case "floppyDog": Color(red: 0.89, green: 0.64, blue: 0.4)
        case "borderCollie": Color(red: 0.66, green: 0.72, blue: 0.88)
        case "samoyed": Color(red: 0.93, green: 0.95, blue: 1)
        case "calicoCat": Color(red: 1, green: 0.8, blue: 0.56)
        case "tabbyCat": Color(red: 0.82, green: 0.73, blue: 0.6)
        case "tuxedoCat": Color(red: 0.68, green: 0.73, blue: 0.86)
        default: .white
        }
    }
}

struct Campfire: View {
    let burns: Bool

    var body: some View {
        SteadyTimeline(every: 0.22, paused: !burns) { date in
            let step = burns ? Int(date.timeIntervalSinceReferenceDate / 0.22) : 0
            Canvas { drawing, _ in
                func pixel(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: Color) {
                    drawing.fill(Path(CGRect(x: x * 2, y: y * 2, width: width * 2, height: height * 2)), with: .color(color),
                                 style: FillStyle(antialiased: false))
                }
                let heights = [[6, 11, 14, 9], [8, 13, 11, 7], [5, 10, 15, 10], [7, 14, 12, 6]][abs(step) % 4]
                let colors = [Color(red: 0.95, green: 0.4, blue: 0.2), Color(red: 0.98, green: 0.52, blue: 0.22),
                              Color(red: 1, green: 0.66, blue: 0.28), Color(red: 0.96, green: 0.45, blue: 0.2)]
                for index in 0..<4 { pixel(2 + index * 2, 14 - heights[index] + 1, 3, heights[index], colors[index]) }
                pixel(5, 11, 3, 4, Color(red: 1, green: 0.9, blue: 0.55))
                pixel(1, 15, 11, 1, Color(red: 0.29, green: 0.2, blue: 0.16))
                pixel(0, 14, 13, 1, Color(red: 0.42, green: 0.3, blue: 0.22))
            }
        }
        .frame(width: 26, height: 32)
        .accessibilityHidden(true)
    }
}

/// A request in its strip. Allow shows only beside everything the card would show; a longer request
/// opens the card, so nobody approves the part of a command that happened to fit.
private struct AgentRequest: View {
    let project: String
    let request: AgentApproval.Request
    let language: SettingsLanguage
    let layout: [String]
    let answer: (Bool) -> Void
    let review: () -> Void
    private typealias DateValue = State<Date>
    @DateValue private var settledAt = Date.now

    init(project: String, request: AgentApproval.Request, language: SettingsLanguage, layout: [String],
         answer: @escaping (Bool) -> Void, review: @escaping () -> Void) {
        self.project = project
        self.request = request
        self.language = language
        self.layout = layout
        self.answer = answer
        self.review = review
    }

    var body: some View {
        Group {
            // The strip only counts changed lines, so they are always read on the card. Questions and
            // plans are answered there too.
            if request.diff != nil || request.form != nil {
                shortened
            } else {
                ViewThatFits(in: .vertical) {
                    HStack(spacing: 8) {
                        text.fixedSize(horizontal: false, vertical: true)
                        button("拒絕", tint: .white, resting: 0.16) { answer(false) }
                        button("允許", tint: StatusTone.warning.tint, resting: 0.85) { answer(true) }
                    }
                    shortened
                }
            }
        }
        .frame(height: 52)
        .onAppear { settledAt = .now }
        .onChange(of: layout) { settledAt = .now }
    }

    private var shortened: some View {
        HStack(spacing: 8) {
            text.lineLimit(2).truncationMode(.tail)
            button("查看完整請求", tint: .white, resting: 0.16, action: review)
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                (Text(verbatim: project).fontWeight(.bold) + Text(verbatim: " · " + (request.form.map { language.text($0.title) } ?? request.title(in: language))).fontWeight(.semibold))
                    .foregroundStyle(StatusTone.warning.tint)
                if let diff = request.diff { DiffCounts(diff: diff).fontWeight(.semibold) }
            }
            if let detail = request.detail { Text(verbatim: detail).fontWeight(.semibold) }
            if let effects = RequestEffect.sentence(for: request, in: language) {
                Text(verbatim: effects).fontWeight(.semibold).foregroundStyle(StatusTone.warning.tint)
            }
            if !request.summary.isEmpty {
                Text(verbatim: request.summary).font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(request.detail == nil ? 1 : 0.7))
            }
        }
        .font(.system(size: 11))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ title: String, tint: Color, resting: Double, action: @escaping () -> Void) -> some View {
        Button {
            // A click aimed at what was here before the strips moved must not answer.
            guard Date.now.timeIntervalSince(settledAt) >= NotchController.approvalClickDelay else { return }
            action()
        } label: {
            Text(language.text(title))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(resting > 0.5 ? .black : .white)
                .fixedSize()
                .padding(.horizontal, 13)
                .frame(height: 28)
                .hoverHighlight(Capsule(), tint: tint, resting: resting, hover: 0.15)
        }
        .buttonStyle(.press)
    }
}

extension AgentSession {
    var title: String { project ?? source.fullName }
}

private extension AgentSession {
    var symbol: String {
        if state == .askedForApproval { return "hand.raised.fill" }
        return isAwaitingHelpers ? "hourglass" : activity?.kind.icon ?? "ellipsis"
    }
}

extension NotchNotice.Source {
    var lampTint: Color {
        self == .codex ? Color(red: 0.56, green: 0.93, blue: 0.78) : Color(red: 1, green: 0.68, blue: 0.5)
    }
}

extension NotchController {
    /// Its turn began and it has not touched a tool yet. Without steps nobody could tell.
    func isThinking(_ session: AgentSession) -> Bool {
        showsAgentActivity && hookStates[session.source] == .installed && session.activity == nil
            && !session.facesBoss && session.state == .working
    }

    /// The monster before it, or nil while it still thinks. Without steps it is shown at work from the start.
    func foe(of session: AgentSession) -> Foe? { isThinking(session) ? nil : .pick(for: session) }

    var animatesAgents: Bool { motion != .off && isPanelInSight }

    /// "再 3 輪升級", from the finished turns saved for the project. Nothing says how far a turn has come.
    /// The short one is for beside a level, where it is clear what the turns lead to.
    func levelProgress(of project: String?, isShort: Bool = false) -> String? {
        finishedTurns(of: project).map { settingsLanguage.format(isShort ? "再 %d 輪" : "再 %d 輪升級", QuestLevel.turnsLeft(wins: $0)) }
    }

    func contextWords(_ id: String) -> String? {
        contextLeft[id].map { settingsLanguage.format("對話空間剩 %d%%", $0) }
    }

    /// What an animal on the page is called aloud.
    func describe(_ session: AgentSession, won: Bool) -> String {
        let language = settingsLanguage
        return [topics[session.id], session.title, session.source.fullName, won ? language.text("做完了") : agentDoing(session),
                AgentSession.elapsed(since: session.started, now: .now, language: language), contextWords(session.id),
                session.levelText(in: language), levelProgress(of: session.project),
                session.helpers.isEmpty ? nil : language.format("%d 隻一起做", session.helpers.count + 1)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// What a winner says for itself.
    func describe(_ win: QuestWin) -> String {
        let language = settingsLanguage
        return [win.foe.map { language.format("打敗%@", language.text($0.name)) } ?? language.text("做完了"),
                win.session.levelText(in: language), levelProgress(of: win.session.project)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    func agentDoing(_ session: AgentSession) -> String {
        let language = settingsLanguage
        if session.state == .askedForApproval {
            return switch pendingApprovals[session.id]?.request.form {
            case .questions: language.text("等你回答")
            case .plan: language.text("等你看計畫")
            case nil: language.text("要求批准")
            }
        }
        if session.isAwaitingHelpers { return language.text("等待子代理") }
        guard let activity = session.activity else {
            // Without steps nobody knows whether it thinks or works.
            let hasSteps = showsAgentActivity && hookStates[session.source] != .outdated
            return language.text(hasSteps ? "思考中" : "工作中")
        }
        return language.format(activity.kind.format, activity.object)
    }
}
