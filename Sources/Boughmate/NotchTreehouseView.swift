import SwiftUI

/// The agents at work as animals in a treehouse at night. One on its own works on a branch; one with
/// subagents sits with them around a campfire; one that waits for approval turns yellow and its
/// request opens below the tree; the last to finish sleeps in the hollow. It changes only on hook
/// events; between them only the animals and the fires move, and only while the panel is in sight.
struct NotchTreehouseView: View {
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

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var moves: Bool { controller.animatesAgents && !reduceMotion }

    // MARK: Size

    @MainActor
    private static func layout(_ controller: NotchController) -> TreehouseLayout {
        TreehouseLayout(sessions: controller.agentSessions.values, width: controller.agentsPageWidth)
    }

    @MainActor
    private static func showsGrid(_ controller: NotchController) -> Bool {
        !controller.agentSessions.isEmpty &&
            (controller.showsAllAgents || controller.agentsPageWidth < TreehouseLayout.minimumWidth)
    }

    private static func columns(_ width: CGFloat) -> Int { max(1, Int((width - 32) / 180)) }

    /// The page follows its tree, so one agent does not leave a tall empty panel.
    @MainActor
    static func contentHeight(_ controller: NotchController) -> CGFloat {
        let count = controller.agentSessions.count
        guard count > 0 else {
            return layout(controller).height + restingTitleHeight + CGFloat(NotchNotice.Source.allCases.count) * hookRowHeight + 10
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
        TreehouseLayout.ordered(controller.agentSessions.values).compactMap { session in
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
            if grid { everyone } else { tree(layout) }
            if controller.agentSessions.isEmpty {
                resting
            } else {
                requestStrips(layout)
                if let source = Self.staleHookSource(controller) { hookNote(source) }
            }
        }
        .frame(width: controller.agentsPageWidth)
        .background(alignment: .top) {
            TreehouseScene(layout: layout, showsTree: !grid).equatable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.refreshHookStates()
        }
    }

    // MARK: The tree

    private func tree(_ layout: TreehouseLayout) -> some View {
        let sessions = controller.agentSessions
        return ZStack(alignment: .topLeading) {
            Color.clear
            sleeper(layout)
            ForEach(layout.places) { place in
                if let session = sessions[place.id] {
                    if place.isCamp { camp(session, at: place, layout) } else { seat(session, at: place, layout) }
                }
            }
            // Over everyone, so no neighbour covers what it says.
            ForEach(layout.places) { place in
                if let session = sessions[place.id] { bubble(session, at: place, layout) }
            }
            if layout.hidden > 0 {
                pill(language.format("還有 %d 個助理", layout.hidden)) { controller.showsAllAgents = true }
                    .position(x: layout.trunkX, y: layout.height - 18)
            }
        }
        .frame(width: layout.width, height: layout.height)
        .animation(moves ? .easeInOut(duration: 0.35) : nil, value: layout)
    }

    private func seat(_ session: AgentSession, at place: TreehouseLayout.Place, _ layout: TreehouseLayout) -> some View {
        Button { controller.switchToAgent(appID: session.appID) } label: {
            VStack(spacing: 11) {
                animal(session, size: TreehouseLayout.animalSize)
                name(session, detail: session.helpers.isEmpty ? nil : "+\(session.helpers.count)")
                    .frame(maxWidth: layout.width / 2 - 70)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 16)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover($0, session.id) }
        .modifier(AgentDescription(controller: controller, session: session))
        .overlay(alignment: .top) {
            if session.state == .working, session.activity?.kind == .message { plane.offset(x: 40, y: 2) }
        }
        .position(x: place.x, y: place.y - TreehouseLayout.animalSize + 39.5)
    }

    /// The paper plane beside whoever is writing to another agent. The hook names a conversation,
    /// not a session on the tree, so the plane leaves without a destination.
    private var plane: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(0..<3) { Circle().fill(.white.opacity(0.3 + 0.2 * Double($0))).frame(width: 2, height: 2).padding(.bottom, CGFloat($0) * 4) }
            Image(systemName: "paperplane.fill").font(.system(size: 12)).padding(.bottom, 10)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func camp(_ session: AgentSession, at place: TreehouseLayout.Place, _ layout: TreehouseLayout) -> some View {
        let shown = session.helpers.prefix(layout.helpersShown)
        let extra = session.helpers.count - shown.count
        let middle = place.x + (CGFloat(shown.count) * TreehouseLayout.helperSpacing + 32) / 2
        return Group {
            Campfire(burns: moves)
                .position(x: TreehouseLayout.fireX(place), y: place.y - 16)
            Button { controller.switchToAgent(appID: session.appID) } label: {
                animal(session, size: TreehouseLayout.animalSize).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover($0, session.id) }
            .modifier(AgentDescription(controller: controller, session: session))
            .position(x: place.x, y: place.y - TreehouseLayout.animalSize / 2)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, helper in
                TreehouseSprite(controller: controller, animal: TreehouseAnimal.pick(for: helper.id, taken: [session.animal]),
                                pose: Self.pose(helper.activity), size: TreehouseLayout.helperSize)
                    .contentShape(Rectangle())
                    .onHover { hover($0, session.id + "/" + helper.id) }
                    .accessibilityElement()
                    .accessibilityLabel(says(helper))
                    .position(x: TreehouseLayout.helperX(place, index), y: place.y - TreehouseLayout.helperSize / 2)
            }
            if extra > 0 {
                Text(verbatim: "+\(extra)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .position(x: TreehouseLayout.helperX(place, shown.count) - 4, y: place.y - 14)
                    .accessibilityLabel(language.format("還有 %d 個子代理", extra))
            }
            name(session, detail: language.format("%d 隻一起做", session.helpers.count + 1))
                .frame(maxWidth: layout.width / 2 - 50)
                .fixedSize(horizontal: false, vertical: true)
                .position(x: middle, y: place.y + 13)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func animal(_ session: AgentSession, size: CGFloat) -> some View {
        TreehouseSprite(controller: controller, animal: session.animal, pose: Self.pose(session), size: size,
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

    /// Around a fire the last to move says what it does; on a branch only the one under the pointer.
    @ViewBuilder
    private func bubble(_ session: AgentSession, at place: TreehouseLayout.Place, _ layout: TreehouseLayout) -> some View {
        let shown = Array(session.helpers.prefix(layout.helpersShown))
        if place.isCamp {
            let pointed = shown.firstIndex { session.id + "/" + $0.id == hovered }
            let speaker = pointed ?? (hovered == session.id ? nil : shown.firstIndex { $0.id == session.lastMover })
            let doing = speaker.map { shown[$0].activity != nil } ?? (session.activity != nil || session.isAwaitingHelpers)
            if doing || pointed != nil || hovered == session.id || session.state == .askedForApproval {
                speech(speaker.map { says(shown[$0]) } ?? says(session, timed: hovered == session.id),
                       x: speaker.map { TreehouseLayout.helperX(place, $0) } ?? place.x,
                       // A subagent's bubble also clears the ears of the taller agent beside it.
                       y: place.y - TreehouseLayout.animalSize + (speaker == nil ? 0 : 6), layout)
            }
        } else if hovered == session.id {
            speech(says(session, timed: true), x: place.x, y: place.y - TreehouseLayout.animalSize, layout)
        }
    }

    private func speech(_ text: String, x: CGFloat, y: CGFloat, _ layout: TreehouseLayout) -> some View {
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
                    .frame(width: 230, alignment: .center)
                    // Near an edge the bubble slides in and its tail stays over the animal.
                    .offset(x: min(max(x, 125), layout.width - 125) - x, y: -4)
            }
            .position(x: x, y: max(26, y))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func sleeper(_ layout: TreehouseLayout) -> some View {
        let last = controller.restingAgents.last { Date.now.timeIntervalSince($0.lastEvent) < NotchController.agentSessionTimeout }
        // With nobody at work and nobody to rest, the house bear keeps the hollow warm.
        if let animal = last?.animal ?? (controller.agentSessions.isEmpty ? "napBear" : nil) {
            Button { controller.switchToAgent(appID: last?.appID) } label: {
                TreehouseSprite(controller: controller, animal: animal, pose: .sleep, size: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(last != nil)
            .help(last.map { $0.title + " · " + language.text("做完了，在休息") } ?? "")
            .accessibilityLabel(last.map { $0.title + " · " + language.text("做完了，在休息") } ?? "")
            .accessibilityHidden(last == nil)
            .position(x: layout.trunkX, y: layout.hollowY - 15)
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
                if controller.showsAllAgents, controller.agentsPageWidth >= TreehouseLayout.minimumWidth {
                    pill(language.text("回到樹上")) { controller.showsAllAgents = false }
                }
            }
            .frame(height: Self.gridHeaderHeight)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 0) {
                    ForEach(TreehouseLayout.ordered(controller.agentSessions.values)) { session in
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

    private func requestStrips(_ layout: TreehouseLayout) -> some View {
        let requests = Self.requests(controller)
        let shown = requests.prefix(Self.requestLimit)
        // When a strip or the tree above it changes, what is under the pointer changed too.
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

    /// Nobody at work: says for each agent whether it would show up here, from its hooks rather than
    /// from the notification switches, since sessions arrive with those off too.
    private var resting: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(language.text("目前沒有助理在工作"))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .frame(height: Self.restingTitleHeight, alignment: .top)
            TimelineView(.everyMinute) { context in
                VStack(spacing: 0) {
                    ForEach(NotchNotice.Source.allCases, id: \.self) { source in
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
        .padding(.bottom, 10)
    }
}

/// Reads an agent out in full, since the tree shows only its name and an icon.
private struct AgentDescription: ViewModifier {
    @ObservedObject var controller: NotchController
    let session: AgentSession

    func body(content: Content) -> some View {
        let language = controller.settingsLanguage
        let app = AgentApp.running(session.appID)
        content
            .accessibilityLabel([session.title, session.source.fullName, controller.agentDoing(session),
                                 AgentSession.elapsed(since: session.started, now: .now, language: language)].joined(separator: " · "))
            .accessibilityHint(app.map { language.format("切換到 %@", $0.localizedName ?? $0.bundleIdentifier ?? "") } ?? "")
    }
}

/// A pet standing on something, in its own coat.
private struct TreehouseSprite: View {
    @ObservedObject var controller: NotchController
    let animal: String
    let pose: NotchPetPose
    let size: CGFloat
    var tint: Color?

    var body: some View {
        Group {
            if let pet = controller.petCatalog.pets.first(where: { $0.id == animal }) {
                PetArtwork(pet: pet, pose: pet.motion(pose) == nil ? .walk : pose, animates: controller.animatesAgents,
                           tint: tint ?? Self.coat(animal), stands: true)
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

private struct Campfire: View {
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

/// The night, the tree and the ground, drawn once for each layout.
private struct TreehouseScene: View, Equatable {
    let layout: TreehouseLayout
    let showsTree: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.layout == rhs.layout && lhs.showsTree == rhs.showsTree }

    var body: some View {
        Canvas { drawing, size in
            var scene = Painter(drawing: drawing, size: size, layout: layout)
            scene.paint(showsTree: showsTree)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private struct Painter {
        let drawing: GraphicsContext
        let size: CGSize
        let layout: TreehouseLayout
        /// The same leaves and stars every time the scene is drawn.
        var seed: UInt64 = 11

        private static let bark = Color(red: 0.31, green: 0.215, blue: 0.17)
        private static let shade = Color(red: 0.22, green: 0.15, blue: 0.125)
        private static let light = Color(red: 0.42, green: 0.3, blue: 0.225)

        mutating func random() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 40) / CGFloat(1 << 24)
        }

        func pixel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
            func snap(_ value: CGFloat) -> CGFloat { (value / 2).rounded() * 2 }
            drawing.fill(Path(CGRect(x: snap(x), y: snap(y), width: snap(width), height: snap(height))), with: .color(color),
                         style: FillStyle(antialiased: false))
        }

        func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ opacity: Double) {
            let color = Color(red: 1, green: 0.62, blue: 0.27)
            drawing.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                         with: .radialGradient(Gradient(colors: [color.opacity(opacity), .clear]), center: CGPoint(x: x, y: y),
                                               startRadius: 0, endRadius: radius))
        }

        mutating func paint(showsTree: Bool) {
            let ground = showsTree ? layout.groundY : size.height
            // The sky starts clear, so the panel's own background carries on from the header.
            func edge(_ step: Int) -> CGFloat { (CGFloat(step) * ground / 16).rounded() * 2 }
            for step in 0..<8 {
                // Bands that overlapped would show as lines, since each is translucent.
                pixel(0, edge(step), size.width, edge(step + 1) - edge(step),
                      Color(red: 0.05, green: 0.115, blue: 0.2).opacity(Double(step) / 7 * 0.95))
            }
            guard showsTree else { return }
            for _ in 0..<Int(size.width * ground / 2600) {
                pixel(random() * size.width, random() * ground * 0.9, 2, 2, .white.opacity(0.12 + 0.45 * random()))
            }
            for index in 0...Int(size.width / 56) {
                let tall = 34 + random() * 44, x = CGFloat(index) * 56 + random() * 16 - 8
                for row in 0..<Int(tall / 4) {
                    let wide = CGFloat(row) * 2.4 + 2
                    pixel(x - wide / 2, ground - tall + CGFloat(row) * 4, wide, 4, Color(red: 0.035, green: 0.085, blue: 0.13))
                }
            }
            pixel(0, ground, size.width, size.height - ground + 2, Color(red: 0.075, green: 0.14, blue: 0.105))
            for _ in 0..<Int(size.width / 4) {
                pixel(random() * size.width, ground - 4 + random() * max(8, size.height - ground), 2, 4, Color(red: 0.13, green: 0.24, blue: 0.16))
            }
            for place in layout.places where place.isCamp {
                glow(TreehouseLayout.fireX(place), place.y - 12, 104, 0.4)
            }
            trunk(to: ground)
            let seats = layout.places.filter { !$0.isCamp }
            if seats.isEmpty {
                // An empty branch each side, so the tree still looks like one.
                branch(x: size.width / 2 - size.width * 0.31, y: ground - 34, isLeft: true)
                branch(x: size.width / 2 + size.width * 0.31, y: ground - 42, isLeft: false)
            }
            for seat in seats { branch(x: seat.x, y: seat.y, isLeft: seat.isLeft) }
            // The crown's own boughs, high above anyone.
            for step in 0..<Int(size.width * 0.31 / 2) {
                for side in [-1, 1] as [CGFloat] {
                    let thick = max(4, 8 - CGFloat(step) / 14)
                    pixel(layout.trunkX + side * CGFloat(step) * 2, 26 - CGFloat(step) / 24, 2, thick, Self.shade)
                }
            }
            for (x, y, radius, count) in [(0.5, 26.0, 34.0, 250), (0.19, 22, 27, 140), (0.8, 21, 28, 150)] as [(CGFloat, CGFloat, CGFloat, Int)] {
                leaves(size.width * x, y, radius, count)
            }
            for seat in seats { laptop(seat) }
        }

        private mutating func trunk(to ground: CGFloat) {
            let x = layout.trunkX
            for y in stride(from: CGFloat(0), to: ground + 10, by: 2) {
                let wide = 42 + max(0, y - ground + 34) * 0.8
                pixel(x - wide / 2, y, wide, 2, Self.bark)
                pixel(x - wide / 2, y, 6, 2, Self.light)
                pixel(x + wide / 2 - 8, y, 8, 2, Self.shade)
            }
            for _ in 0..<Int(ground / 7) { pixel(x - 13 + random() * 22, 30 + random() * (ground - 40), 2, 6 + random() * 8, Self.shade) }
            pixel(x - 18, layout.hollowY - 34, 36, 36, Self.shade)
            pixel(x - 14, layout.hollowY - 38, 28, 42, Self.shade)
            pixel(x - 16, layout.hollowY - 32, 32, 32, Color(red: 0.08, green: 0.055, blue: 0.055))
        }

        private mutating func branch(x: CGFloat, y: CGFloat, isLeft: Bool) {
            let side: CGFloat = isLeft ? -1 : 1
            let start = layout.trunkX + side * 20
            let length = abs(x - start) + 74
            for step in 0...Int(length / 2) {
                let along = CGFloat(step) * 2 / length
                let thick = 11 - 5 * along + max(0, 0.16 - along) * 70
                let left = start + side * CGFloat(step) * 2
                pixel(left, y, 2, thick, Self.bark)
                pixel(left, y, 2, 2, Self.light)
                pixel(left, y + thick - 2, 2, 2, Self.shade)
            }
            leaves(start + side * length, y, 14, 46)
            // A lantern near the trunk, where no name hangs.
            let lamp = start + side * 34
            pixel(lamp, y + 10, 2, 8, Self.shade)
            pixel(lamp - 3, y + 18, 8, 10, Color(red: 1, green: 0.82, blue: 0.45))
            glow(lamp + 1, y + 23, 26, 0.32)
        }

        private mutating func leaves(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ count: Int) {
            let greens = [Color(red: 0.13, green: 0.3, blue: 0.22), Color(red: 0.18, green: 0.4, blue: 0.27), Color(red: 0.27, green: 0.52, blue: 0.32)]
            for index in 0..<count {
                let angle = random() * 2 * .pi, distance = random().squareRoot() * radius
                pixel(x + cos(angle) * distance * 1.7, y + sin(angle) * distance * 0.7, 6, 4, greens[index * 3 / count])
            }
        }

        /// The screen's light tells the services apart.
        private func laptop(_ seat: TreehouseLayout.Place) {
            let x = seat.x + (seat.isLeft ? 32 : -54)
            pixel(x, seat.y - 18, 22, 14, Color(red: 0.55, green: 0.6, blue: 0.68))
            pixel(x + 2, seat.y - 16, 18, 10, seat.source.lampTint)
            pixel(x - 2, seat.y - 4, 26, 4, Color(red: 0.42, green: 0.46, blue: 0.53))
        }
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
        .frame(height: 52)
        .onAppear { settledAt = .now }
        .onChange(of: layout) { settledAt = .now }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            (Text(verbatim: project).fontWeight(.bold) + Text(verbatim: " · " + request.tool).fontWeight(.semibold))
                .foregroundStyle(StatusTone.warning.tint)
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

private extension AgentSession {
    var title: String { project ?? source.fullName }

    var symbol: String {
        if state == .askedForApproval { return "hand.raised.fill" }
        return isAwaitingHelpers ? "hourglass" : activity?.kind.icon ?? "ellipsis"
    }
}

private extension NotchNotice.Source {
    var lampTint: Color {
        self == .codex ? Color(red: 0.56, green: 0.93, blue: 0.78) : Color(red: 1, green: 0.68, blue: 0.5)
    }
}

extension NotchController {
    fileprivate var animatesAgents: Bool { motion != .off && isPanelInSight }

    fileprivate func agentDoing(_ session: AgentSession) -> String {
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
