import SwiftUI

/// The agents at work as animals on a quest at night. One on its own fights a monster; one with
/// subagents leads them against a boss; one that has not touched a tool yet thinks by the campfire;
/// one that waits for approval turns yellow and its request opens below the field; the last to finish
/// recovers at the tent. It changes only on hook events; between them only the animals, the monsters
/// and the fire move, and only while the panel is in sight.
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
    private static func layout(_ controller: NotchController) -> QuestLayout {
        QuestLayout(sessions: controller.agentSessions.values, width: controller.agentsPageWidth,
                    thinking: Set(controller.agentSessions.values.filter(controller.isThinking).map(\.id)))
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
            return layout(controller).height + restingTitleHeight + (controller.questLog.shown() == nil ? 0 : logHeight)
                + CGFloat(controller.hookSourcesToMention().count) * hookRowHeight + 6
        }
        let requests = CGFloat(min(requestLimit, self.requests(controller).count))
        let columns = columns(controller.agentsPageWidth)
        let main = showsGrid(controller)
            ? gridHeaderHeight + min(gridLimit, CGFloat((count + columns - 1) / columns) * cellHeight) + 10
            : layout(controller).height
        return main + (requests > 0 ? requests * requestHeight + 8 : 0) + (staleHookSource(controller) == nil ? 0 : hookNoteHeight)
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
            if grid { everyone } else { field(layout) }
            if controller.agentSessions.isEmpty {
                resting
            } else {
                requestStrips(layout)
                if let source = Self.staleHookSource(controller) { hookNote(source) }
            }
        }
        .frame(width: controller.agentsPageWidth)
        .background(alignment: .top) {
            QuestScene(layout: layout, showsField: !grid, event: controller.questEvent).equatable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.refreshHookStates()
        }
    }

    // MARK: The field

    private func field(_ layout: QuestLayout) -> some View {
        let sessions = controller.agentSessions
        return ZStack(alignment: .topLeading) {
            Color.clear
            Campfire(burns: moves).position(x: QuestLayout.fire.x, y: QuestLayout.fire.y - 16)
            sleeper
            // Whoever stands further away is drawn first.
            ForEach(layout.places.sorted { $0.y < $1.y }) { place in
                if let session = sessions[place.id] { fighter(session, at: place, layout) }
            }
            // Over everyone, so no neighbour covers what it says.
            ForEach(layout.places) { place in
                if let session = sessions[place.id] { bubble(session, at: place, layout) }
            }
            if layout.hidden > 0 {
                pill(language.format("還有 %d 個助理", layout.hidden)) { controller.showsAllAgents = true }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 14)
                    .padding(.top, 4)
            }
        }
        .frame(width: layout.width, height: layout.height)
        .animation(moves ? .easeInOut(duration: 0.5) : nil, value: layout)
    }

    private func fighter(_ session: AgentSession, at place: QuestLayout.Place, _ layout: QuestLayout) -> some View {
        let isAsking = session.state == .askedForApproval
        let helpers = Array(session.helpers.prefix(QuestLayout.helperLimit).enumerated())
        return ZStack(alignment: .topLeading) {
            if place.role != .thinker {
                Duel(foe: .pick(for: session, isBoss: place.role == .party),
                     weapon: place.role == .party ? nil : Weapon(session.activity?.kind),
                     isBack: place.isBack, foeOffset: place.foeX - place.x, fights: moves && !isAsking)
                    .frame(width: 170, height: 64)
                    .position(x: place.x + 85, y: place.y - 32)
            }
            if place.role == .party {
                ForEach(helpers.sorted { QuestLayout.helper(place, $0.offset).y < QuestLayout.helper(place, $1.offset).y },
                        id: \.element.id) { index, helper in
                    let spot = QuestLayout.helper(place, index)
                    QuestSprite(controller: controller, animal: QuestAnimal.pick(for: helper.id, taken: [session.animal]),
                                pose: Self.pose(helper.activity), size: QuestLayout.helperSize)
                        .contentShape(Rectangle())
                        .onHover { hover($0, session.id + "/" + helper.id) }
                        .accessibilityElement()
                        .accessibilityLabel(says(helper))
                        .position(x: spot.x, y: spot.y - QuestLayout.helperSize / 2)
                }
            }
            Button { controller.switchToAgent(appID: session.appID) } label: {
                animal(session, size: place.size).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover($0, session.id) }
            .modifier(AgentDescription(controller: controller, session: session))
            .position(x: place.x, y: place.y - place.size / 2)
            if isAsking {
                Text(verbatim: "!")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(StatusTone.warning.tint)
                    .position(x: place.x, y: place.y - place.size - 8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else if session.activity?.kind == .message, place.role == .solo {
                plane.position(x: place.x + place.size / 2 + 4, y: place.y - place.size - 4)
            }
            name(session, detail: detail(session, at: place))
                .frame(maxWidth: place.room)
                .fixedSize(horizontal: false, vertical: true)
                .position(x: place.middle, y: place.y + (place.role == .party ? 17 : 12))
                .onTapGesture { controller.switchToAgent(appID: session.appID) }
                .accessibilityHidden(true)
        }
        .frame(width: layout.width, height: layout.height)
    }

    private func detail(_ session: AgentSession, at place: QuestLayout.Place) -> String? {
        if place.role == .party { return language.format("%d 隻一起做", session.helpers.count + 1) }
        if !session.helpers.isEmpty { return "+\(session.helpers.count)" }
        return session.level.map { "Lv.\($0)" }
    }

    /// The paper plane beside whoever is writing to another agent. The hook names a conversation,
    /// not a session on the field, so the plane leaves without a destination.
    private var plane: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(0..<3) { Circle().fill(.white.opacity(0.3 + 0.2 * Double($0))).frame(width: 2, height: 2).padding(.bottom, CGFloat($0) * 4) }
            Image(systemName: "paperplane.fill").font(.system(size: 12)).padding(.bottom, 10)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func animal(_ session: AgentSession, size: CGFloat) -> some View {
        QuestSprite(controller: controller, animal: session.animal, pose: Self.pose(session), size: size,
                        tint: session.state == .askedForApproval ? StatusTone.warning.tint : nil)
    }

    private func name(_ session: AgentSession, detail: String?) -> some View {
        let asking = session.state == .askedForApproval
        return HStack(spacing: 5) {
            Image(systemName: session.symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(asking ? StatusTone.warning.tint : session.source.lampTint)
            Text(verbatim: session.title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(asking ? StatusTone.warning.tint : .white)
                .truncationMode(.middle)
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

    private func speech(_ text: String, x: CGFloat, y: CGFloat, room: CGFloat = 230, _ layout: QuestLayout) -> some View {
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

    @ViewBuilder
    private var sleeper: some View {
        let last = controller.restingAgents.last { Date.now.timeIntervalSince($0.lastEvent) < NotchController.agentSessionTimeout }
        // With nobody at work and nobody to rest, the house bear keeps the camp.
        if let animal = last?.animal ?? (controller.agentSessions.isEmpty ? "napBear" : nil) {
            let title = last.map { rested in
                ([rested.title, language.text("做完了，在休息")] + (rested.leveledUp ? [language.text("升級了") + " Lv.\(rested.level ?? 1)"] : []))
                    .joined(separator: " · ")
            } ?? ""
            Button { controller.switchToAgent(appID: last?.appID) } label: {
                QuestSprite(controller: controller, animal: animal, pose: .sleep, size: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(last != nil)
            .help(title)
            .accessibilityLabel(title)
            .accessibilityHidden(last == nil)
            .position(x: QuestLayout.bed.x, y: QuestLayout.bed.y - 15)
            if let last {
                Healing(rises: moves).position(x: QuestLayout.bed.x + 2, y: QuestLayout.bed.y - 40)
                if last.leveledUp, let level = last.level {
                    Text(verbatim: "Lv.\(level) ↑")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(Self.tint)
                        .shadow(color: .black, radius: 1)
                        .position(x: QuestLayout.bed.x + 76, y: QuestLayout.bed.y - 58)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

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
        return timed ? doing + " · " + AgentSession.elapsed(since: session.started, now: .now, language: language) : doing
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
                Text(language.format("%d 個助理在工作", controller.agentSessions.count))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer()
                if controller.showsAllAgents, controller.agentsPageWidth >= QuestLayout.minimumWidth {
                    pill(language.text("回到冒險")) { controller.showsAllAgents = false }
                }
            }
            .frame(height: Self.gridHeaderHeight)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 0) {
                    ForEach(QuestLayout.ordered(controller.agentSessions.values)) { session in
                        Button { controller.switchToAgent(appID: session.appID) } label: {
                            HStack(spacing: 8) {
                                animal(session, size: 38)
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
                        .buttonStyle(.plain)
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
        controller.settingsCategory = .notifications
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

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Self.tint)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(.black.opacity(0.45), in: Capsule())
                .hoverHighlight(Capsule(), tint: Self.tint, resting: 0.14, hover: 0.12)
        }
        .buttonStyle(.plain)
    }

    /// Nobody at work: what the week came to, and any hooks that need a hand. Hooks count rather than
    /// the notification switches, since sessions arrive with those off too.
    private var resting: some View {
        VStack(alignment: .leading, spacing: 0) {
            let log = controller.questLog.shown()
            HStack {
                Text(language.text("目前沒有助理在工作"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer(minLength: 8)
                if let log {
                    Text(verbatim: language.format(log.isLast ? "上週完成 %d 輪" : "本週完成 %d 輪", log.week.wins))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Self.tint)
                }
            }
            .lineLimit(1)
            .frame(height: Self.restingTitleHeight, alignment: .top)
            if let log { self.log(log.week) }
            TimelineView(.everyMinute) { context in
                VStack(spacing: 0) {
                    ForEach(controller.hookSourcesToMention(), id: \.self) { source in
                        let state = controller.hookStates[source] ?? .notInstalled
                        HStack(spacing: 8) {
                            Image(systemName: source.icon)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(source.lampTint)
                                .frame(width: 18)
                            Text(verbatim: source.fullName).font(.system(size: 12, weight: .semibold, design: .rounded))
                            Text(verbatim: controller.hookCaption(for: source, state: state, now: max(context.date, .now)))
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
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func log(_ week: QuestLog.Week) -> some View {
        HStack(spacing: 8) {
            ForEach(week.ranked.prefix(Self.logLimit), id: \.name) { name, entry in
                HStack(spacing: 8) {
                    QuestSprite(controller: controller, animal: entry.animal, pose: .walk, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: name)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .truncationMode(.middle)
                        HStack(spacing: 6) {
                            Text(verbatim: language.format("%d 輪", entry.wins)).foregroundStyle(.white.opacity(0.75))
                            Text(verbatim: entry.level > entry.from ? "Lv.\(entry.from) → \(entry.level)" : "Lv.\(entry.level)")
                                .foregroundStyle(entry.level > entry.from ? Self.tint : .white.opacity(0.75))
                        }
                        .font(.system(size: 11).monospacedDigit())
                    }
                    Spacer(minLength: 0)
                }
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: Self.logHeight - 6)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: Self.logHeight, alignment: .top)
    }
}

/// Reads an agent out in full, since the field shows only its name and an icon.
private struct AgentDescription: ViewModifier {
    @ObservedObject var controller: NotchController
    let session: AgentSession

    func body(content: Content) -> some View {
        let language = controller.settingsLanguage
        let app = AgentApp.running(session.appID)
        content
            .accessibilityLabel([session.title, session.source.fullName, controller.agentDoing(session),
                                 AgentSession.elapsed(since: session.started, now: .now, language: language)]
                .joined(separator: " · ")
                + (session.helpers.isEmpty ? "" : " · " + language.format("%d 隻一起做", session.helpers.count + 1)))
            .accessibilityHint(app.map { language.format("切換到 %@", $0.localizedName ?? $0.bundleIdentifier ?? "") } ?? "")
    }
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
                PetArtwork(pet: pet, pose: pet.motion(pose) == nil ? .walk : pose, animates: !isBadge && !holdsStill && controller.animatesAgents,
                           tint: tint ?? Self.coat(animal), stands: !isBadge)
                    // The sparrow's artwork faces left, and monsters come from the right.
                    .scaleEffect(x: animal == "snowSparrow" ? -1 : 1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
            // The strip only counts changed lines, so they are always read on the card.
            if request.diff != nil {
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
                (Text(verbatim: project).fontWeight(.bold) + Text(verbatim: " · " + request.tool).fontWeight(.semibold))
                    .foregroundStyle(StatusTone.warning.tint)
                if let diff = request.diff { DiffCounts(diff: diff).fontWeight(.semibold) }
            }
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
        .buttonStyle(.plain)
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
            && session.helpers.isEmpty && session.state == .working
    }

    var animatesAgents: Bool { motion != .off && isPanelInSight }

    func agentDoing(_ session: AgentSession) -> String {
        let language = settingsLanguage
        if session.state == .askedForApproval { return language.text("要求批准") }
        if session.isAwaitingHelpers { return language.text("等待子代理") }
        guard let activity = session.activity else {
            // Without steps nobody knows whether it thinks or works.
            let hasSteps = showsAgentActivity && hookStates[session.source] != .outdated
            return language.text(hasSteps ? "思考中" : "工作中")
        }
        return language.format(activity.kind.format, activity.object)
    }
}
