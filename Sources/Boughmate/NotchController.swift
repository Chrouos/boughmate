import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Owns the panel: where it sits, how big it is, when it opens and closes, and the settings. Each
/// feature keeps its data in a model of its own, which this starts and stops.
@MainActor
final class NotchController: NSObject, NSApplicationDelegate, ObservableObject {
    static let widthRange = -20.0...220.0
    static let thicknessRange = 12.0...72.0
    static let defaultThickness = 28.0
    static let hoverDelayRange = 0.1...0.8
    nonisolated static let compactTextHeight: CGFloat = 34
    static let compactMusicSideWidth: CGFloat = 120
    static let minimumCompactMusicSideWidth: CGFloat = 100
    /// To give way to menu bar icons the title gets as short as the widest reading, the network's.
    static let tightCompactMusicSideWidth: CGFloat = 80
    static let defaultCompactStatusHeight: CGFloat = 30
    static let compactStatusHeightRange: ClosedRange<CGFloat> = 16...88
    private static let compactContentKey = "notch.compactContent"
    private static let compactMusicPreviewKey = "notch.compactMusicPreview"
    private static let compactLyricsPlacementKey = "notch.compactLyricsPlacement"
    private static let compactStatusWidthOffsetKey = "notch.compactStatusWidthOffset"
    private static let compactStatusHeightKey = "notch.compactStatusHeight"
    static let compactDiscSize: CGFloat = 22
    static let compactDiscBackgroundSize: CGFloat = 28
    static let compactDiscGap: CGFloat = 7
    private static let compactStatusMetricsKey = "notch.compactStatusMetrics"
    private static let lyricsPreferenceKey = "notch.systemLyricsEnabled"
    private static let pinnedAppsKey = "notch.pinnedApps"
    private static let homeLayoutKey = "notch.homeLayout"

    @Published private(set) var isExpanded = false
    @Published private(set) var isResizingForToggle = false
    @Published private(set) var shapeSize = CGSize(width: 148, height: 28)
    @Published private(set) var cameraInset: CGFloat = 0
    @Published private(set) var cameraWidth: CGFloat = 0
    @Published private(set) var collapsedWidth: CGFloat = 148
    /// The width the collapsed bar has while no menu bar icon is in its way.
    @Published private(set) var fullCollapsedWidth: CGFloat = 148
    /// The side of the collapsed bar that the pet stands on, or the notice badge in its place.
    @Published private(set) var companionSide = BarFit.Side.right
    @Published private(set) var displayOptions: [DisplayOption] = []
    @Published private(set) var activeDisplayName: String?
    @Published var settingsCategory: SettingsCategory? = .general
    @Published var settingsLanguage: SettingsLanguage {
        didSet {
            guard settingsLanguage != oldValue else { return }
            defaults.set(settingsLanguage.rawValue, forKey: "notch.settingsLanguage")
            if NSApp?.mainMenu != nil { NSApp.mainMenu = AppMenu.make(for: self) }
            menuBarTuck.redraw()
            updateDisplayOptions()
        }
    }
    var shouldRevealStatusSizeInSettings = false
    @Published private(set) var notices = NotchNotices() {
        didSet { updatePetMood() }
    }
    static let noticeGap: CGFloat = 7
    var expandedNoticeRowHeight: CGFloat { max(34, noticeSize) }
    static let noticeDisplayDuration: TimeInterval = 8
    /// After this long the pet lets go of a notice, read or not.
    static let noticeLifetime: TimeInterval = 60
    @Published private(set) var noticeWidth: CGFloat = 0
    /// The room the pet takes beside the bar, on the side of `companionSide`.
    @Published private(set) var petWidth: CGFloat = 0
    @Published private(set) var petDiameter: CGFloat = 0
    @Published private(set) var petBottomSpace: CGFloat = 0
    /// The pet fills the collapsed bar's row, so it follows the bar's thickness instead of a
    /// separate size setting. Thin bars keep a recognisable minimum; thick ones stop at the maximum.
    static let petSizeRange: ClosedRange<CGFloat> = 24...60
    /// The expanded panel has room to spare beside it, so the pet grows to half the panel's body,
    /// up to this size, and shrinks back when the panel collapses.
    static let expandedPetMaximum: CGFloat = 96
    /// The left record and the right pet grow with the bar up to this size.
    static let compactSideMaximum: CGFloat = 60
    @Published var petEnabled: Bool {
        didSet {
            defaults.set(petEnabled, forKey: "pet.enabled")
            positionPanel()
            scheduleNoticeTimeout()
        }
    }
    @Published var selectedPetID: String {
        didSet { defaults.set(selectedPetID, forKey: "pet.species") }
    }
    let petMood = NotchPetMood()
    @Published private(set) var petCatalog = NotchPetCatalog.load()
    /// The pet a new install starts with, whatever other pets sort ahead of it.
    static let defaultPetID = "snowSparrow"
    var selectedPet: NotchPetDefinition? {
        petCatalog.pets.first { $0.id == selectedPetID }
            ?? petCatalog.pets.first { $0.id == Self.defaultPetID }
            ?? petCatalog.pets.first
    }

    /// When Settings last reloaded the pets, so the button visibly confirms it ran.
    @Published private(set) var petsReloadedAt: Date?

    func reloadPets(from directory: URL = NotchPetCatalog.userDirectory) {
        petCatalog = NotchPetCatalog.load(userDirectory: directory)
        petsReloadedAt = .now
        positionPanel()
    }

    /// Adds a pet from a file the person picked or dropped, and shows it straight away.
    @discardableResult
    func installPet(from file: URL, into directory: URL = NotchPetCatalog.userDirectory) throws -> NotchPetDefinition {
        let pet = try NotchPetCatalog.install(file, into: directory)
        reloadPets(from: directory)
        selectedPetID = pet.id
        petEnabled = true
        return pet
    }
    /// Agents' notices arrive without a sound or a banner while a meeting with a link is under
    /// way, since a shared screen shows the banner and the project name to everyone.
    @Published var quietInMeetings: Bool {
        didSet { defaults.set(quietInMeetings, forKey: "notifications.quietInMeetings") }
    }

    /// A calendar event with a meeting link is in progress. Uses the events meeting reminders
    /// already loaded, so nothing more is read; without reminders this is never true.
    func isInMeeting(at now: Date = .now) -> Bool {
        meetingReminderEnabled && calendarModel.access == .granted &&
            calendarModel.agenda.timed.contains { $0.meeting != nil && $0.isInProgress(at: now) }
    }

    // MARK: Terminal tabs

    /// Tells the tabs of a terminal apart, which macOS allows only after asking. While it is off no
    /// terminal is asked anything.
    @Published private(set) var knowsTerminalTabs: Bool
    /// What macOS allows, for the supported terminals that are open. Read while Settings shows it.
    @Published private(set) var terminalPermissions: [TerminalTab.App: TerminalTab.Permission] = [:]

    var frontAppID: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    /// Seconds since the keyboard, mouse or trackpad was last used.
    var idleTime: () -> TimeInterval = {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
    /// An agent often works in the tab left in front, so after this long nobody is taken to be looking.
    static let awayTime: TimeInterval = 120
    var isTabInFront: @Sendable (TerminalTab) async -> Bool = { await $0.isInFront() }
    var showTab: @Sendable (TerminalTab) async -> Bool = { await $0.show() }
    var readTerminalPermissions: @Sendable (_ prompting: Bool) async -> [TerminalTab.App: TerminalTab.Permission] = {
        await TerminalTab.permissions(prompting: $0)
    }
    var askForTerminal: @Sendable (TerminalTab.App) async -> Void = { await TerminalTab.ask($0) }
    var readTabTitle: @Sendable (TerminalTab) async -> String? = { await $0.title() }
    /// What each session's tab says it is about, by session ID. Read when a turn begins and when it ends,
    /// and never saved.
    @Published private(set) var topics: [String: String] = [:]
    func name(of session: AgentSession) -> String { topics[session.id] ?? session.title }

    private func readTopic(_ key: String) {
        guard knowsTerminalTabs, let session = agentSessions[key] ?? restingAgents.last(where: { $0.id == key }),
              let tab = TerminalTab(appID: session.appID, tty: session.tty) else { return }
        Task { [weak self, readTabTitle] in
            guard let title = await readTabTitle(tab), let self, self.knowsTerminalTabs else { return }
            let known = Set(self.agentSessions.keys).union(self.restingAgents.map(\.id))
            guard known.contains(key), let topic = TerminalTab.topic(title, project: session.project) else { return }
            self.topics = self.topics.filter { known.contains($0.key) }.merging([key: topic]) { $1 }
        }
    }

    /// Brings an app forward, or nil when it is not open.
    var activation: (_ appID: String?) -> (() -> Bool)? = { appID in
        AgentApp.running(appID).map { app in { app.activate() } }
    }
    lazy var playAlert: (AlertEvent) -> Void = { [sounds] in sounds.play($0) }

    func setKnowsTerminalTabs(_ enabled: Bool) {
        guard knowsTerminalTabs != enabled else { return }
        knowsTerminalTabs = enabled
        defaults.set(enabled, forKey: "notifications.terminalTabs")
        terminalPermissions = [:]
        topics = [:]
        if enabled { Task { await refreshTerminalPermissions(prompting: true) } }
    }

    /// `prompting` lets macOS ask, so only a click may set it.
    func refreshTerminalPermissions(prompting: Bool = false) async {
        guard knowsTerminalTabs else { return }
        let permissions = await readTerminalPermissions(prompting)
        if knowsTerminalTabs, terminalPermissions != permissions { terminalPermissions = permissions }
    }

    /// The notice is in already, but quiet. It is heard once the terminal says that another tab is in
    /// front, or does not answer in time.
    private func announce(_ notice: NotchNotice, unlessLookingAt tab: TerminalTab) {
        let limit = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(TerminalTab.timeLimit)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.announce(notice)
        }
        Task { [weak self, isTabInFront] in
            let isInFront = await isTabInFront(tab)
            limit.cancel()
            guard let self, !(isInFront && self.frontAppID() == tab.app.rawValue) else { return }
            self.announce(notice)
        }
    }

    private func announce(_ notice: NotchNotice) {
        var updated = notices
        guard updated.announce(notice, answerable: Set(pendingApprovals.keys), begun: begunSessions) else { return }
        playAlert(notice.kind == .approval ? .approval : .reply)
        let changedVisibleNotice = notices.visible != updated.visible
        notices = updated
        if changedVisibleNotice { refreshNotice() }
    }

    @Published var automaticNoticeBanner: Bool {
        didSet {
            defaults.set(automaticNoticeBanner, forKey: "notifications.automaticBanner")
            updateOpensBanners()
            refreshNotice()
        }
    }
    /// Sessions with a turn under way, by "source:session". A session whose end event never
    /// arrives (the agent was killed, or no Interrupt hook is registered) is dropped
    /// `agentSessionTimeout` after its last event so the pet can rest.
    @Published private(set) var agentSessions: [String: AgentSession] = [:] {
        didSet {
            // The circle beside the collapsed bar appears with the first session and leaves with the last.
            if oldValue.isEmpty != agentSessions.isEmpty, wins.isEmpty, compactAgentsEnabled { compactAgentsChanged() }
            if agentSessions.isEmpty, showsAllAgents { showsAllAgents = false }
            if agentSessions.isEmpty, showsQuestLog { showsQuestLog = false }
            if oldValue != agentSessions { fitAgentsPage() }
            if oldValue.keys != agentSessions.keys { devServers.setWorking(Set(agentSessions.keys)) }
            updatePetMood()
        }
    }
    /// How much room each Claude Code session has before it is compacted, in percent, by the same keys. Only
    /// the status line says it, so a Codex session has none. It is never saved.
    @Published private(set) var contextLeft: [String: Int] = [:]
    /// Turns that just finished, the latest last, while their monsters fall and their animals go
    /// home. Several can finish close together; all stay until the last is over, since one leaving
    /// early would pull the others out of place.
    @Published private(set) var wins: [QuestWin] = [] {
        didSet {
            guard oldValue.isEmpty != wins.isEmpty, agentSessions.isEmpty, compactAgentsEnabled else { return }
            compactAgentsChanged()
        }
    }
    /// The latest of them whose project just gained a level.
    var levelUp: AgentSession? { wins.last { $0.session.leveledUp }?.session }
    private var winEnd: Task<Void, Never>?

    /// Drops the celebrations once all are over, or waits until they are.
    func expireWins(now: Date = .now) {
        winEnd?.cancel()
        winEnd = nil
        guard let last = wins.map(\.ends).max() else { return }
        if last <= now { return keepingStep { wins.removeAll() } }
        winEnd = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0.01, last.timeIntervalSinceNow))) } catch { return }
            self?.expireWins()
        }
    }

    /// The session is at work again, so it neither celebrates nor rests.
    private func setOut(_ key: String) {
        rest(nil, id: key)
        if wins.contains(where: { $0.id == key }) { wins.removeAll { $0.id == key } }
    }
    /// The fight takes the collapsed bar, or gives it back, so the readings behind it stop or start.
    private func compactAgentsChanged() {
        guard !isExpanded else { return }
        if compactContent == .automatic {
            supplementalStatusClosingUntil = nil
            updatePanelObservation()
        }
        // Someone who starts work brings a tucked bar out for a moment; the last to leave does not.
        updatePanelSize(peeks: showsCompactAgents)
    }
    /// Shows the agents at work while collapsed: in the bar itself when it picks its own content,
    /// otherwise as a circle on its left.
    @Published var compactAgentsEnabled: Bool {
        didSet {
            guard compactAgentsEnabled != oldValue else { return }
            defaults.set(compactAgentsEnabled, forKey: "notifications.compactAgents")
            compactAgentsChanged()
        }
    }
    /// Sessions that finished their turn and wait for the next prompt, the latest last. The latest
    /// sleeps at the camp.
    @Published private(set) var restingAgents: [AgentSession] = []
    /// Whoever sleeps at the camp: the last to finish and celebrate. `QuestBed` says until when.
    var sleeper: AgentSession? { finishedAgents().last }
    /// Those worth going back to, the latest last: not for long, and not once the app they ran in is closed.
    func finishedAgents(now: Date = .now) -> [AgentSession] {
        restingAgents.filter { agent in
            now.timeIntervalSince(agent.lastEvent) < Self.agentSessionTimeout && !wins.contains { $0.id == agent.id }
                && (agent.appID == nil || activation(agent.appID) != nil)
        }
    }

    private func questPlace(of key: String) -> QuestLayout.Place? { NotchQuestView.layout(self).places.first { $0.id == key } }

    /// Where an animal is now, which on its way is not the place it has.
    private struct Whereabouts {
        let place: QuestLayout.Place
        let spot: QuestSpot
        let isOnItsWay: Bool
        let hasWon: Bool
    }

    private func whereabouts() -> [String: Whereabouts] {
        let now = Date.now
        return Dictionary(uniqueKeysWithValues: NotchQuestView.layout(self).places.map { place in
            if agentSessions[place.id] == nil, let win = wins.first(where: { $0.id == place.id }) {
                let place = win.leftFrom ?? place, spot = win.spot(from: place.spot, at: now)
                return (place.id, Whereabouts(place: place, spot: spot ?? place.spot, isOnItsWay: spot != nil, hasWon: true))
            }
            let walk = agentSessions[place.id]?.walk(to: place.spot).flatMap { now < $0.ends ? $0 : nil }
            return (place.id, Whereabouts(place: place, spot: walk?.spot(at: now) ?? place.spot, isOnItsWay: walk != nil, hasWon: false))
        })
    }

    /// Whoever is on its way, leaves the fire or is called back goes on from where it is when the change gives
    /// it another place. Those who stand in the field just move over.
    private func keepingStep(_ change: () -> Void) {
        let before = whereabouts()
        change()
        for place in NotchQuestView.layout(self).places {
            guard let old = before[place.id] else { continue }
            let hasMoved = old.place.spot != place.spot
            if let session = agentSessions[place.id] {
                if session.state == .askedForApproval || session.isAwaitingHelpers {
                    // It stands there at once, and does not go back to the road once it is answered.
                    if session.departure != nil { agentSessions[place.id]?.departure = nil }
                    if old.isOnItsWay || (old.place.role == .thinker && hasMoved) { agentSessions[place.id]?.shortcuts += 1 }
                } else if old.hasWon ? hasMoved || old.isOnItsWay : hasMoved && (old.isOnItsWay || old.place.role == .thinker) {
                    agentSessions[place.id]?.departure = AgentSession.Departure(from: old.spot, at: .now)
                } else if old.hasWon {
                    agentSessions[place.id]?.departure = nil
                }
            } else if old.hasWon, old.isOnItsWay, hasMoved, let index = wins.firstIndex(where: { $0.id == place.id }) {
                wins[index].leftFrom = old.place
            }
        }
    }

    private func rest(_ session: AgentSession?, id: String) {
        restingAgents.removeAll { $0.id == id }
        guard let session else { return }
        restingAgents = (restingAgents + [session]).suffix(8)
    }

    /// A project keeps its animal while Boughmate runs, and no two share one while there are enough.
    private var projectAnimals: [String: String] = [:]
    private func animal(for project: String) -> String {
        if let animal = projectAnimals[project] { return animal }
        let working = Set(agentSessions.values.map(\.animal)), owned = working.union(projectAnimals.values)
        let animal = QuestAnimal.pick(for: project, taken: owned.count < QuestAnimal.all.count ? owned : working)
        projectAnimals[project] = animal
        return animal
    }

    /// Times the turns. It stands still while the Mac sleeps.
    var turnClock: () -> TurnMeter.Instant = { .now }

    /// Finished turns by project, which make its level. Keyed by a hash, so no project name is saved.
    private lazy var questWins = defaults.dictionary(forKey: "quest.wins") as? [String: Int] ?? [:]
    /// The finished turns saved for a project, or nil when the session names none.
    func finishedTurns(of project: String?) -> Int? { project.map { questWins[QuestLevel.key($0)] ?? 0 } }
    private func level(of project: String?) -> Int? { finishedTurns(of: project).map(QuestLevel.level) }

    /// A turn that really finished: its monster is beaten, its project one turn further, and its
    /// animal goes home to rest.
    private func win(_ finished: AgentSession) {
        let foe = foe(of: finished), time = finished.meter.finished(at: turnClock())
        var session = finished
        session.lastEvent = .now
        session.isAwaitingHelpers = false
        session.settleApprovals()
        // Its turn was over before it got there.
        if whereabouts()[session.id]?.isOnItsWay == true { session.shortcuts += 1 }
        if let project = session.project {
            let before = level(of: project)
            questWins[QuestLevel.key(project), default: 0] += 1
            defaults.set(questWins, forKey: "quest.wins")
            session.level = level(of: project)
            session.leveledUp = session.level != before
            // Others at work in the same project are at its new level too.
            for key in agentSessions.keys where session.leveledUp && agentSessions[key]?.project == project {
                agentSessions[key]?.level = session.level
            }
            questLog.record(project, animal: session.animal, from: before ?? 1, level: session.level ?? 1, time: time)
            defaults.set(try? JSONEncoder().encode(questLog), forKey: "quest.log")
        }
        wins.append(QuestWin(session: session, foe: foe, at: .now))
        expireWins()
        rest(session, id: session.id)
        petMood.turnFinished()
    }
    /// Unlike the wins, it names its projects, since a list of hashes would tell nobody anything.
    @Published private(set) var questLog = QuestLog()
    @Published private(set) var questEvent: QuestEvent?

    /// The quest page shows everyone in a grid instead, for more agents than the field has places.
    @Published var showsAllAgents = false {
        didSet { if oldValue != showsAllAgents { fitAgentsPage() } }
    }
    /// The week's log opened below the field while agents work; with nobody at work it always shows.
    @Published var showsQuestLog = false {
        didSet { if oldValue != showsQuestLog { fitAgentsPage() } }
    }
    /// How wide the quest page is when open: its own width, or wider if the notch is set wider.
    @Published var agentsPageWidth: CGFloat = NotchQuestView.width

    /// The page grows with the requests below the field, so the panel follows it while it is open.
    private func fitAgentsPage() {
        guard isExpanded, selectedTab == .agents, !isResizingForToggle,
              agentsPageHeight != NotchQuestView.contentHeight(self) else { return }
        positionPanel(duration: tabTransitionDuration, timing: .easeInEaseOut)
    }

    private var agentsPageHeight: CGFloat = 0

    /// What each agent's settings file says about Boughmate's hooks, read when the agents page opens.
    @Published private(set) var hookStates: [NotchNotice.Source: HookSetup.InstallState] = [:] {
        didSet { if oldValue != hookStates { fitAgentsPage() } }
    }
    var readHookState: (NotchNotice.Source) -> HookSetup.InstallState = { source in
        HookSetup.hookState(for: source, file: HookSetup.configURL(for: source))
    }
    func refreshHookStates() {
        hookStates = Dictionary(uniqueKeysWithValues: NotchNotice.Source.allCases.map { ($0, readHookState($0)) })
    }
    /// The agents page names the files and programs agents work with. Off, it shows only who is at work.
    @Published var showsAgentActivity: Bool {
        didSet {
            defaults.set(showsAgentActivity, forKey: "notifications.agentActivity")
            guard !showsAgentActivity else { return }
            for key in agentSessions.keys { agentSessions[key]?.hideActivity() }
        }
    }

    /// A step inside a turn. Hooks in the background can arrive late, so a step of a turn that has ended does
    /// not start a session: it would come back with nothing left to end it.
    func receiveReport(_ report: AgentReport) {
        // What someone types while Claude Code writes its last words, or just before they press Esc, becomes a
        // turn of its own, without a prompt event. Its first tool has the new turn's name.
        if agentSessions[report.session] == nil, case .using(_, nil) = report.step, let turn = report.turn,
           let earlier = endedTurns[report.session], let ended = earlier.turn, ended != turn {
            keepingStep {
                begin(earlier.id, source: earlier.source, project: earlier.project, appID: earlier.appID, tty: earlier.tty, turn: turn, now: turnClock())
            }
        }
        guard var session = agentSessions[report.session] else { return }
        let wasAsking = session.state == .askedForApproval
        let now = turnClock()
        session.apply(report.step, at: now)
        if case .using(_, nil) = report.step { session.enter(report.turn) }
        // While the notch holds a request, whoever asked can only be on a call made beside it.
        if case .using(_, let helper) = report.step, pendingApprovals[report.session]?.asker != helper ?? "" {
            session.meter.stepped(helper ?? "", at: now)
        }
        if !showsAgentActivity { session.hideActivity() }
        session.lastEvent = .now
        keepingStep { agentSessions[report.session] = session.isOver ? nil : session }
        // A subagent alone shows that its agent's turn is over only if that turn's end was heard.
        if session.isOver, endedTurns[report.session] != nil { devServers.endTurn(of: report.session) }
        if report.session.hasPrefix("codex:"), case .resolved = report.step { noteCodexTrust() }
        // Answered in the agent: its buttons go, and once nobody waits the hand and the notice too.
        guard wasAsking else { return }
        let answered = pendingApprovals[report.session].map { !session.isWaiting(asker: $0.asker, call: $0.call) } ?? false
        guard session.state == .working || answered else { return }
        if answered { passPendingApproval(session: report.session) }
        settleAnsweredApproval(session: report.session)
    }
    /// The last turn of each session that has ended one and not begun another.
    private var endedTurns: [String: AgentSession] = [:]
    var activeAgentSessions: Set<String> { Set(agentSessions.keys) }
    private var agentSessionExpiry: Task<Void, Never>?
    static let agentSessionTimeout: TimeInterval = 3 * 60 * 60
    static let noticeSizeRange: ClosedRange<CGFloat> = 20...60
    static let defaultNoticeSize: CGFloat = 24
    var noticeBannerHeight: CGFloat { noticeSize + 10 }
    static let noticeBannerGap: CGFloat = 6
    static let baseNoticeBannerWidth: CGFloat = 290
    /// The banner's contents grow with the size setting, so a larger banner is larger text and
    /// icons rather than the same contents in a taller capsule. 1 at the default size.
    var noticeBannerScale: CGFloat { noticeBannerHeight / (Self.defaultNoticeSize + 10) }
    var noticeBannerWidth: CGFloat { Self.baseNoticeBannerWidth * noticeBannerScale }
    @Published private(set) var noticeBannerSpace: CGFloat = 0
    @Published private(set) var noticeBannerInset: CGFloat = 0
    /// The approval card: the request's details and its buttons, a few lines tall.
    var approvalCardScale: CGFloat { min(noticeBannerScale, 1.4) }
    /// The card grows with the request up to a dozen lines; past that the request scrolls. A question
    /// gets the room to show all its options at once, and a plan more lines to read.
    var approvalCardHeight: CGFloat {
        let width = approvalCardBaseWidth - 20
        let content: CGFloat = if let pending = visiblePendingApproval, let question = pending.question {
            QuestionForm.height(question, width: width).clamped(to: 28...320)
        } else if case .plan(let plan) = visiblePendingApproval?.request.form {
            PlanText.height(plan, width: width).clamped(to: 28...300) + PlanText.noteHeight
        } else if let request = visiblePendingApproval?.request {
            ApprovalRequestText.height(request, width: width, language: settingsLanguage).clamped(to: 28...(request.diff == nil ? 170 : 230))
        } else {
            28
        }
        return (72 + content) * approvalCardScale
    }
    /// Changed lines and plans get more width, so they wrap less.
    private var approvalCardBaseWidth: CGFloat {
        guard let request = visiblePendingApproval?.request else { return 340 }
        if case .plan = request.form { return 460 }
        return request.diff == nil ? 340 : 460
    }
    var approvalCardWidth: CGFloat { approvalCardBaseWidth * approvalCardScale }
    @Published var codexNoticesEnabled: Bool {
        didSet { defaults.set(codexNoticesEnabled, forKey: "notifications.codex") }
    }
    @Published var claudeNoticesEnabled: Bool {
        didSet { defaults.set(claudeNoticesEnabled, forKey: "notifications.claude") }
    }
    private func noticesEnabled(for source: NotchNotice.Source) -> Bool {
        source == .codex ? codexNoticesEnabled : claudeNoticesEnabled
    }
    @Published var noticeSize: CGFloat {
        didSet {
            defaults.set(Double(noticeSize), forKey: "notifications.size")
            if noticeWidth > 0 || noticeBannerSpace > 0 { positionPanel() }
        }
    }
    @Published var noticeStyle: NoticeStyle {
        didSet { defaults.set(noticeStyle.rawValue, forKey: "notifications.style") }
    }
    /// The chosen sound for each event, observed by Settings on its own.
    let sounds: AlertSoundPlayer
    /// When each source last sent any hook event, kept across launches so Settings can show
    /// whether a source's hooks are connected at all.
    @Published private(set) var lastAgentEventDates: [NotchNotice.Source: Date] = [:]
    /// When Boughmate last rewrote each source's hooks. Codex runs a changed hook only after
    /// someone trusts it, so until an event arrives after this, Settings says how.
    @Published private(set) var hooksWrittenDates: [NotchNotice.Source: Date] = [:]

    static func noteHooksWritten(for source: NotchNotice.Source, in defaults: UserDefaults, at date: Date = .now) {
        defaults.set(date.timeIntervalSince1970, forKey: "notifications.hooksWritten." + source.rawValue)
    }

    func noteHooksWritten(for source: NotchNotice.Source) {
        Self.noteHooksWritten(for: source, in: defaults)
        hooksWrittenDates[source] = .now
        refreshHookStates()
    }

    /// Codex trusts each hook on its own, so older ones still arriving say nothing of a new one.
    /// A finished tool comes from the newest.
    private func noteCodexTrust() {
        guard let written = hooksWrittenDates[.codex], codexTrustedDate.map({ $0 < written }) ?? true else { return }
        codexTrustedDate = .now
        defaults.set(Date.now.timeIntervalSince1970, forKey: "notifications.codexTrusted")
    }
    private lazy var codexTrustedDate: Date? = (defaults.object(forKey: "notifications.codexTrusted") as? Double)
        .map(Date.init(timeIntervalSince1970:))

    /// The sources the quest page has something to say about: hooks to update or trust, or none
    /// working yet. An agent someone never set up is not brought up beside one that works.
    func hookSourcesToMention() -> [NotchNotice.Source] {
        func state(_ source: NotchNotice.Source) -> HookSetup.InstallState { hookStates[source] ?? .notInstalled }
        func works(_ source: NotchNotice.Source) -> Bool {
            guard state(source) == .installed, lastAgentEventDates[source] != nil else { return false }
            guard source == .codex, let written = hooksWrittenDates[source] else { return true }
            return codexTrustedDate.map { $0 >= written } ?? false
        }
        let anyWorks = NotchNotice.Source.allCases.contains(where: works)
        return NotchNotice.Source.allCases.filter { !works($0) && !(anyWorks && state($0) == .notInstalled) }
    }

    /// Whether a source's hooks reach this app, in a line for Settings and the agents page.
    func hookCaption(for source: NotchNotice.Source, state: HookSetup.InstallState, now: Date) -> String {
        let language = settingsLanguage
        switch state {
        case .notInstalled: return language.text("尚未設定 hook")
        case .outdated: return language.text("hook 需要更新")
        case .installed: break
        }
        let lastEvent = lastAgentEventDates[source]
        // Codex skips a hook it has not been told to trust, and every rewrite needs trusting again.
        if source == .codex, let written = hooksWrittenDates[source], codexTrustedDate.map({ $0 < written }) ?? true {
            return language.text("已設定，請在 Codex 執行 /hooks 信任它們")
        }
        guard let date = lastEvent else {
            return language.text(source == .codex ? "已設定，請在 Codex 執行 /hooks 信任它們" : "已設定，等待第一個事件")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        return language.format("上次收到事件 %@", formatter.localizedString(for: min(date, now), relativeTo: now))
    }

    // MARK: Approvals

    /// An agent's approval request can be answered from the notch.
    @Published var approvesInNotch: Bool {
        didSet {
            defaults.set(approvesInNotch, forKey: "notifications.approveInNotch")
            guard !approvesInNotch, !pendingApprovals.isEmpty else { return }
            pendingApprovals.keys.forEach(passPendingApproval)
            refreshNotice()
        }
    }
    /// Requests waiting for Allow or Deny, by "source:session".
    @Published private(set) var pendingApprovals: [String: PendingApproval] = [:] {
        didSet {
            guard oldValue != pendingApprovals else { return }
            if let opened = notices.visible?.sessionID, notices.isReviewing, oldValue[opened] != nil, pendingApprovals[opened] == nil {
                notices.unopen(session: opened)
            }
            fitAgentsPage()
        }
    }
    private var approvalServer: ApprovalServer?
    /// Read from the agent's settings on each request, which is rare enough to cost nothing.
    var approvalHookWaits: (NotchNotice.Source) -> Bool = { source in
        HookSetup.waitsForApproval(source: source, file: HookSetup.configURL(for: source))
    }

    /// The request behind the notice on show, when the notch can still answer it.
    var visiblePendingApproval: PendingApproval? {
        guard let notice = notices.visible, notice.kind == .approval else { return nil }
        return pendingApprovals[notice.sessionID]
    }

    func startApprovalServer(_ server: ApprovalServer?) {
        approvalServer = server
        approvalServer?.onRequest = { [weak self] in self?.receiveApproval($0) }
        approvalServer?.onReport = { [weak self] in self?.receiveReport($0) }
        approvalServer?.onClose = { [weak self] in self?.approvalHookLeft(connection: $0, answered: $1) }
    }

    /// Shows the request as news first, then keeps the hook waiting only when someone can answer:
    /// the feature is on, the source's notices are on, no meeting is under way, and the agent's
    /// settings make it wait for the answer.
    func receiveApproval(_ incoming: ApprovalServer.Incoming) {
        // Until it is registered below, nobody could tell that the notch can answer the new request.
        isTakingApproval = true
        handleAgentEvent(incoming.info)
        isTakingApproval = false
        guard let source = incoming.info["source"].flatMap(NotchNotice.Source.init(rawValue:)),
              let session = incoming.info["session"] else {
            approvalServer?.reply(incoming.connection, .pass)
            return
        }
        let key = source.rawValue + ":" + session
        let shown = notices.current?.sessionID == key || notices.waiting.contains { $0.sessionID == key }
        guard approvesInNotch, noticesEnabled(for: source), shown, !keepsCard(session: key, from: incoming.info["agent"]), !(quietInMeetings && isInMeeting()), approvalHookWaits(source) else {
            approvalServer?.reply(incoming.connection, .pass)
            refreshNotice()
            return
        }
        passPendingApproval(session: key)
        pendingApprovals[key] = PendingApproval(connection: incoming.connection, request: incoming.request,
                                                asker: incoming.info["agent"] ?? "", call: incoming.info["call"] ?? "",
                                                deadline: .now.addingTimeInterval(incoming.wait),
                                                handsOver: source == .codex)
        pendingApprovals[key]?.draft = pendingApprovals[key]?.questions.map(QuestionDraft.init)
        refreshNotice()
    }

    /// The sessions whose question already has a choice.
    private var begunSessions: Set<String> { Set(pendingApprovals.filter { $0.value.draft?.isBegun == true }.keys) }

    /// Whether the person is busy with a request of this session and another of its agents asks. The new
    /// request then waits in the agent's own window, since a session has one card at a time.
    private func keepsCard(session key: String, from agent: String?) -> Bool {
        guard let held = pendingApprovals[key], held.asker != agent ?? "" else { return false }
        return held.draft?.isBegun == true || (notices.isReviewing && notices.visible?.sessionID == key)
    }

    /// Allow or Deny from the card. The agent goes on, so the notice goes.
    func answerApproval(_ notice: NotchNotice, allow: Bool) {
        answerApproval(session: notice.sessionID, allow: allow)
    }

    func answerApproval(session key: String, allow: Bool) {
        answerApproval(session: key, allow ? .allow : .deny)
    }

    private func answerApproval(session key: String, _ decision: AgentApproval.Decision) {
        guard let pending = pendingApprovals.removeValue(forKey: key) else { return }
        agentSessions[key]?.meter.waited(pending.asker, pending.call, until: turnClock())
        approvalServer?.reply(pending.connection, decision)
        settleAnsweredApproval(session: key, answering: pending)
    }

    /// Opens the card with the whole request, for one a row has no room to show in full.
    func reviewApproval(session key: String) {
        guard pendingApprovals[key] != nil else { return }
        cancelNoticeExit()
        notices.review(session: key, answerable: Set(pendingApprovals.keys))
        refreshNotice()
    }

    /// The card's buttons. A click aimed at what was under the pointer before the card dropped in,
    /// or before the next question took its place, must not answer it, so clicks in its first
    /// moments are ignored.
    func answerApprovalFromCard(_ notice: NotchNotice, allow: Bool) {
        guard let pending = pendingApprovals[notice.sessionID],
              takesClick(on: pending, session: notice.sessionID) else { return }
        answerApproval(notice, allow: allow)
    }

    /// `drawn` is the request the clicked button was drawn for, with the question it showed.
    private func takesClick(on drawn: PendingApproval, session key: String) -> Bool {
        guard let shown = approvalCardShown, pendingApprovals[key]?.face == shown.face, drawn.face == shown.face
        else { return false }
        return Date.now.timeIntervalSince(shown.date) >= Self.approvalClickDelay
    }

    /// Chooses an option of the question on the card. A single question with a single answer goes out at once.
    func chooseFromCard(_ notice: NotchNotice, _ drawn: PendingApproval, option: Int) {
        let key = notice.sessionID
        guard takesClick(on: drawn, session: key), let question = drawn.question else { return }
        if drawn.answersAtOnce {
            answerApproval(session: key, .answer([[option]]))
        } else {
            changeDraft(session: key) { $0.choose(option, of: question) }
        }
    }

    /// Goes to the question before or after the one on the card.
    func turnQuestion(_ notice: NotchNotice, _ drawn: PendingApproval, by steps: Int) {
        guard takesClick(on: drawn, session: notice.sessionID) else { return }
        changeDraft(session: notice.sessionID) { $0.move(by: steps) }
    }

    private func changeDraft(session key: String, _ change: (inout QuestionDraft) -> Void) {
        guard var pending = pendingApprovals[key], var draft = pending.draft else { return }
        change(&draft)
        pending.draft = draft
        pendingApprovals[key] = pending
        if approvalCardShown?.face != pending.face { approvalCardShown = (pending.face, .now) }
        positionPanel()
    }

    /// Sends the answers once every question has one.
    func sendAnswersFromCard(_ notice: NotchNotice, _ drawn: PendingApproval) {
        guard takesClick(on: drawn, session: notice.sessionID),
              let draft = pendingApprovals[notice.sessionID]?.draft, draft.isComplete else { return }
        answerApproval(session: notice.sessionID, .answer(draft.choices))
    }

    /// Long enough for the card to finish dropping in, short enough not to be noticed.
    static let approvalClickDelay: TimeInterval = 0.6
    /// What the card shows and since when.
    var approvalCardShown: (face: PendingApproval.Face, date: Date)?
    private var approvalCardTop: CGFloat = 0
    private var isTakingApproval = false

    /// Leaves the request to the agent's own window and goes there.
    func answerApprovalInAgent(_ notice: NotchNotice) {
        passPendingApproval(session: notice.sessionID)
        if !switchToAgent(appID: notice.appID, tty: notice.tty, dismissing: notice) { dismissNotice() }
    }

    /// `pending` is the request just answered, unless the session's own step already settled it.
    private func settleAnsweredApproval(session key: String, answering pending: PendingApproval? = nil) {
        if var session = agentSessions[key] {
            if let pending { session.answer(asker: pending.asker, call: pending.call, at: turnClock()) }
            session.lastEvent = .now
            agentSessions[key] = session
            // Another request of the session still waits in the agent's window.
            if session.state == .askedForApproval { return refreshNotice() }
        }
        cancelNoticeExit()
        notices.settleApproval(session: key)
        refreshNotice()
    }

    /// The hook left: answered in the agent, out of time, or the agent stopped it.
    private func approvalHookLeft(connection: Int, answered: Bool) {
        guard let (key, pending) = pendingApprovals.first(where: { $0.value.connection == connection }) else { return }
        pendingApprovals[key] = nil
        if answered {
            settleAnsweredApproval(session: key, answering: pending)
        } else {
            timeHandedOver(pending, session: key)
            refreshNotice()
        }
    }

    /// Codex asks in its own window only once the notch lets go, so nobody can have answered before.
    /// Claude Code asks in both at once, and tells of an answer only when the call has its result.
    private func timeHandedOver(_ pending: PendingApproval, session key: String) {
        guard pending.handsOver else { return }
        agentSessions[key]?.meter.waited(pending.asker, pending.call, until: turnClock())
    }

    /// A request whose notice was closed or pushed out has no card left to answer it.
    private func passUnshownApprovals() {
        let shown = Set(([notices.visible, notices.unread] + notices.waiting).compactMap { $0?.sessionID })
        pendingApprovals.keys.filter { !shown.contains($0) }.forEach(passPendingApproval)
    }

    private func passPendingApproval(session key: String) {
        guard let pending = pendingApprovals.removeValue(forKey: key) else { return }
        timeHandedOver(pending, session: key)
        approvalServer?.reply(pending.connection, .pass)
    }
    @Published private(set) var codexUsage = CodexUsage.State.idle
    @Published private(set) var isRefreshingCodexUsage = false
    var codexSnapshot: CodexUsage.Snapshot? {
        if case .loaded(let snapshot) = codexUsage { return snapshot }
        return nil
    }
    @Published private(set) var codexUsageUpdatedAt: Date? {
        // A new reading can add or drop a pace line, which changes the AI usage page's height.
        didSet {
            fitAIUsagePage()
            scheduleQuotaResets()
            updateUsageGlow()
        }
    }
    /// The latest refresh failed while an earlier reading is still shown; the reading stays so a
    /// brief outage does not blank the gauges.
    @Published private(set) var codexUsageRefreshFailed = false
    @Published var codexRefreshMinutes: Int {
        didSet { defaults.set(codexRefreshMinutes, forKey: "codex.usage.refreshMinutes") }
    }
    private var lastCodexUsageAttempt: ContinuousClock.Instant?
    private var noticeTimeout: Task<Void, Never>?
    /// What the time limit runs for. Other news does not start it again.
    private var timedNotice: (notice: NotchNotice, isOpened: Bool, hasBanner: Bool)?
    private var noticeLifetimeTask: Task<Void, Never>?
    private var noticeExitTask: Task<Void, Never>?
    @Published private(set) var closingNotice: NotchNotice?

    var noticeExitDuration: TimeInterval {
        guard motion != .off, noticeStyle != .still else { return 0 }
        return (noticeStyle == .fade || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            ? 0.12 : motion.duration(expanding: false)
    }

    private var noticeExitRetention: TimeInterval {
        noticeExitDuration > 0 ? noticeExitDuration + 0.02 : 0
    }

    @discardableResult
    func testNotice(kind: NotchNotice.Kind = .reply, source: NotchNotice.Source = .codex, project: String? = nil) -> String {
        let id = UUID().uuidString
        receiveNotice(id: id, kind: kind, source: source, project: project)
        return source.rawValue + ":" + id
    }

    /// Shows a sample notice as an open banner, so the chosen style plays even while the pet carries mail,
    /// or during a meeting, when it waits behind the sample still open.
    func previewNotice() {
        // A card someone can answer keeps its place, and a sample behind it would open once it is answered.
        guard visiblePendingApproval == nil else { return }
        let sample = testNotice(kind: Bool.random() ? .approval : .reply, source: NotchNotice.Source.allCases.randomElement() ?? .codex,
                                project: "Boughmate")
        notices.review(session: sample)
        refreshNotice()
    }

    /// Clicking the banner reads the notice and puts it away without leaving an unread badge.
    func dismissNotice() {
        cancelNoticeExit()
        notices.dismiss()
        refreshNotice()
    }

    /// Brings forward the app the agent runs in, with the agent's tab if it is known, and puts the
    /// notice away, since what is left to do happens there. Returns false when the app is no longer open.
    @discardableResult
    func switchToAgent(appID: String?, tty: String? = nil, dismissing notice: NotchNotice? = nil) -> Bool {
        guard let activate = activation(appID) else { return false }
        if let notice, notices.current?.badgeID == notice.badgeID { dismissNotice() }
        if isExpanded { toggle() }
        // Whoever never chose is asked by macOS on the first click; whoever turned it off is not.
        let isFirst = !knowsTerminalTabs && defaults.object(forKey: "notifications.terminalTabs") == nil
        guard knowsTerminalTabs || isFirst, let tab = TerminalTab(appID: appID, tty: tty) else { return activate() }
        if isFirst {
            knowsTerminalTabs = true
            defaults.set(true, forKey: "notifications.terminalTabs")
        }
        // The tab first, so the one that was selected before does not flash by.
        Task { [askForTerminal, showTab] in
            await askForTerminal(tab.app)
            _ = await showTab(tab)
            _ = activate()
            if isFirst { (Array(agentSessions.keys) + restingAgents.map(\.id)).forEach(readTopic) }
        }
        return true
    }

    func refreshCodexUsage() async {
        guard !isRefreshingCodexUsage, !Task.isCancelled else { return }
        isRefreshingCodexUsage = true
        defer { isRefreshingCodexUsage = false }
        do {
            let snapshot = try await CodexUsage.read()
            try Task.checkCancellation()
            codexUsage = .loaded(snapshot)
            codexUsageUpdatedAt = .now
            codexUsageRefreshFailed = false
        } catch CodexUsage.Failure.executableNotFound {
            guard !Task.isCancelled else { return }
            codexUsage = .executableNotFound
            codexUsageRefreshFailed = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            if codexSnapshot == nil {
                codexUsage = .unavailable
            } else {
                codexUsageRefreshFailed = true
            }
        }
        lastCodexUsageAttempt = .now
    }

    /// One query for a page that opened, unless the last is still recent.
    func refreshStaleCodexUsage() async {
        if let lastCodexUsageAttempt, lastCodexUsageAttempt + .seconds(codexRefreshMinutes * 60) > .now { return }
        await refreshCodexUsage()
    }

    func monitorCodexUsage() async {
        let interval = Duration.seconds(codexRefreshMinutes * 60)
        while !Task.isCancelled {
            do {
                if let lastCodexUsageAttempt, lastCodexUsageAttempt + interval > .now {
                    try await Task.sleep(until: lastCodexUsageAttempt + interval, clock: .continuous)
                } else if isRefreshingCodexUsage {
                    try await Task.sleep(for: .seconds(1))
                } else {
                    await refreshCodexUsage()
                }
            } catch { return }
        }
    }

    func openNotice() {
        if notices.isReviewing {
            closeNoticeSummary()
            return
        }
        notices.open()
        refreshNotice()
    }

    private func receiveNotice(id: String, kind: NotchNotice.Kind, source: NotchNotice.Source, project: String? = nil,
                               folder: String? = nil, appID: String? = nil, tty: String? = nil) {
        var updated = notices
        let staysQuiet = quietInMeetings && isInMeeting()
        // The person may be looking at the agent's tab, which only the terminal can tell.
        let tab = !staysQuiet && knowsTerminalTabs && frontAppID() == appID && idleTime() < Self.awayTime
            ? TerminalTab(appID: appID, tty: tty) : nil
        let notice = NotchNotice(id: id, source: source, date: .now, kind: kind, project: project, folder: folder, appID: appID, tty: tty,
                                 isQuiet: staysQuiet || tab != nil)
        guard updated.receive(notice, answerable: Set(pendingApprovals.keys), begun: begunSessions) else { return }
        if !notice.isQuiet { playAlert(kind == .approval ? .approval : .reply) }
        if !notice.isQuiet, kind == .approval, motion != .off { usageGlow.noteRequest() }
        // One on its way out leaves its room at once, too.
        let changesBanner = notices.visible != updated.visible || closingNotice != nil
        cancelNoticeExit()
        notices = updated
        if changesBanner { refreshNotice() } else { scheduleNoticeLifetime() }
        if let tab { announce(notice, unlessLookingAt: tab) }
    }

    /// Drops sessions that outlived the timeout, then waits for the next one to expire.
    func expireAgentSessions(now: Date = .now) {
        let expired = agentSessions.values.filter { now.timeIntervalSince($0.lastEvent) >= Self.agentSessionTimeout }.map(\.id)
        guard !expired.isEmpty else { return }
        keepingStep { expired.forEach { agentSessions[$0] = nil } }
        expired.forEach(passPendingApproval)
        if expired.reduce(false, { notices.settleApproval(session: $1) || $0 }) { refreshNotice() }
    }

    private func scheduleAgentSessionExpiry() {
        agentSessionExpiry?.cancel()
        agentSessionExpiry = nil
        guard let oldest = agentSessions.values.map(\.lastEvent).min() else { return }
        let delay = max(1, oldest.addingTimeInterval(Self.agentSessionTimeout).timeIntervalSinceNow)
        agentSessionExpiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.expireAgentSessions()
            self.scheduleAgentSessionExpiry()
        }
    }

    /// The AI usage page grows with its pace lines and history, so the panel follows it while it is open.
    private func fitAIUsagePage() {
        guard isExpanded, selectedTab == .aiUsage, aiUsagePageHeight != currentAIUsagePageHeight else { return }
        positionPanel(duration: tabTransitionDuration, timing: .easeInEaseOut)
    }

    private var aiUsagePageHeight: CGFloat = 0
    private var currentAIUsagePageHeight: CGFloat {
        let paceCards = NotchAIUsageView.paceCards(codex: codexSnapshot?.windows ?? [], codexReadAt: codexUsageUpdatedAt,
                                                   claude: claudeUsage, now: .now)
        return NotchAIUsageView.contentHeight(
            paceCards: paceCards,
            shortCards: NotchAIUsageView.shortCards([codexSnapshot?.windows ?? [], claudeUsage?.windows ?? []],
                                                    paceCards: paceCards),
            showsHistory: usageHistorySummary != nil)
    }

    // MARK: Claude Code usage

    /// The last limits Claude Code reported, shared by AI Usage and the Home card.
    @Published private(set) var claudeUsage: ClaudeUsage.Snapshot? {
        didSet {
            fitAIUsagePage()
            scheduleQuotaResets()
            updateUsageGlow()
        }
    }

    // MARK: Usage glow

    let usageGlow = UsageGlowModel()
    private var usageGlowPanel: NSPanel?
    /// Lights the collapsed bar's edge by the readings already at hand; it asks for none itself.
    @Published var usageGlowEnabled: Bool {
        didSet {
            guard usageGlowEnabled != oldValue else { return }
            defaults.set(usageGlowEnabled, forKey: Self.usageGlowKey)
            updateUsageGlow()
        }
    }
    private static let usageGlowKey = "notch.usageGlow"

    private func updateUsageGlow() {
        let had = showsUsageGlow
        usageGlow.show(usageGlowEnabled ? [codexSnapshot?.windows ?? [], claudeUsage?.windows ?? []] : [])
        if showsUsageGlow != had, !isExpanded { positionPanel() }
    }

    private var showsUsageGlow: Bool { usageGlow.services.contains { !$0.isEmpty } }

    /// The glow has a window of its own under the panel, so the panel's size and clicks stay as they are.
    private func prepareUsageGlow(around bar: NSRect, below panel: NSPanel) -> (panel: NSPanel, frame: NSRect)? {
        guard showsUsageGlow else {
            usageGlowPanel?.orderOut(nil)
            return nil
        }
        let margin = UsageGlowView.margin
        let frame = NSRect(x: bar.minX - margin, y: bar.minY - margin, width: bar.width + 2 * margin, height: bar.height + margin)
        let glow = usageGlowPanel ?? makeClickThroughPanel(frame: frame, level: panel.level,
                                                          content: UsageGlowView(model: usageGlow))
        usageGlowPanel = glow
        if !glow.isVisible {
            glow.alphaValue = 0
            glow.setFrame(frame, display: true)
        }
        glow.order(.below, relativeTo: panel.windowNumber)
        return (glow, frame)
    }

    // MARK: Quota resets

    /// A window this full when last read gets a notice the moment it resets; resets of quotas
    /// with room to spare pass quietly.
    static let quotaResetThreshold: Double = 90
    /// The resets waiting to be announced, by notice id.
    private(set) var armedQuotaResets: [String: (source: NotchNotice.Source, title: String, resetsAt: Date)] = [:]
    private var announcedQuotaResets: Set<String> = []
    private var quotaResetTask: Task<Void, Never>?

    /// Arms a notice for every nearly spent window from the latest readings and sleeps until the
    /// first reset. Nothing is read meanwhile; a new reading re-arms.
    func scheduleQuotaResets(now: Date = .now) {
        quotaResetTask?.cancel()
        quotaResetTask = nil
        let format = CodexUsageFormat(language: settingsLanguage)
        var armed: [String: (source: NotchNotice.Source, title: String, resetsAt: Date)] = [:]
        let readings: [(NotchNotice.Source, [AIUsageWindow])] = [(.codex, codexSnapshot?.windows ?? []),
                                                                  (.claude, claudeUsage?.windows ?? [])]
        for (source, windows) in readings {
            for window in windows where window.usedPercent >= Self.quotaResetThreshold {
                guard let seconds = window.resetsAt, seconds > now.timeIntervalSince1970 else { continue }
                let id = "quota-\(source.rawValue)-\(window.windowDurationMins ?? 0)-\(Int(seconds)):reset"
                guard !announcedQuotaResets.contains(id) else { continue }
                armed[id] = (source, format.shortTitle(window), Date(timeIntervalSince1970: seconds))
            }
        }
        armedQuotaResets = armed
        guard let first = armed.values.map(\.resetsAt).min() else { return }
        quotaResetTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, first.timeIntervalSince(now)))) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.announceQuotaResets()
            self.scheduleQuotaResets()
        }
    }

    /// Posts a notice for each armed window whose reset time has come.
    func announceQuotaResets(now: Date = .now) {
        for (id, reset) in armedQuotaResets.sorted(by: { $0.value.resetsAt < $1.value.resetsAt })
            where reset.resetsAt <= now && !announcedQuotaResets.contains(id) {
            announcedQuotaResets.insert(id)
            armedQuotaResets[id] = nil
            receiveNotice(id: id, kind: .quotaReset, source: reset.source, project: reset.title)
        }
    }

    /// Where the status line command saves Claude Code's limits; the screenshots read a sample instead.
    var claudeUsageFile = ClaudeUsage.file

    func reloadClaudeUsage() {
        let saved = try? ClaudeUsage.load(from: claudeUsageFile)
        if saved != claudeUsage { claudeUsage = saved }
    }

    /// Where the agents' logs are; the checks and screenshots point it at samples.
    var usageHistoryStore = UsageHistoryStore()
    private static let usageHistoryKey = "ai.usageHistory"
    @Published var usageHistoryEnabled: Bool {
        didSet {
            defaults.set(usageHistoryEnabled, forKey: Self.usageHistoryKey)
            if !usageHistoryEnabled {
                usageHistorySummary = nil
                usageHistoryDays = [:]
            }
        }
    }
    @Published private(set) var usageHistorySummary: UsageHistorySummary? {
        didSet { fitAIUsagePage() }
    }
    @Published private(set) var usageHistoryDays: [String: UsageHistory.Day] = [:]
    var readsUsageHistory: Bool { usageHistoryEnabled && isPanelInSight }

    /// Shows the saved days at once, then adds what the logs gained since.
    func refreshUsageHistory() async {
        let store = usageHistoryStore
        if usageHistorySummary == nil, let saved = try? await store.saved() { showUsageHistory(saved) }
        do {
            showUsageHistory(try await store.update())
        } catch {
            FileHandle.standardError.write(Data("Boughmate could not save the usage history.\n".utf8))
        }
    }

    private func showUsageHistory(_ history: UsageHistory) {
        guard !Task.isCancelled, usageHistoryEnabled else { return }
        let summary = UsageHistorySummary(days: history.days, weeks: UsageHistoryCard.weeks, now: .now)
        if summary != usageHistorySummary { usageHistorySummary = summary }
        if history.days != usageHistoryDays { usageHistoryDays = history.days }
    }

    @objc private func receiveClaudeUsage(_ notification: Notification) {
        reloadClaudeUsage()
    }

    @objc private func receiveClaudeContext(_ notification: Notification) {
        var info: [String: String] = [:]
        for case let (key as String, value as String) in notification.userInfo ?? [:] { info[key] = value }
        noteContext(info)
    }

    func noteContext(_ info: [String: String]) {
        guard let session = info["session"], !session.isEmpty, session.utf8.count <= 256 else { return }
        let key = NotchNotice.Source.claude.rawValue + ":" + session
        let left = info["left"].flatMap(Int.init).flatMap { (0...100).contains($0) ? $0 : nil }
        guard contextLeft[key] != left else { return }
        contextLeft[key] = left
        // Sessions that closed without saying so do not pile up.
        if contextLeft.count > 64 {
            let known = Set(agentSessions.keys).union(restingAgents.map(\.id)).union([key])
            contextLeft = contextLeft.filter { known.contains($0.key) }
        }
    }

    /// Which services the Home AI usage card lists; one card covers every service so the gallery does not grow.
    @Published var homeShowsCodex: Bool {
        didSet { defaults.set(homeShowsCodex, forKey: "home.ai.codex") }
    }
    @Published var homeShowsClaude: Bool {
        didSet { defaults.set(homeShowsClaude, forKey: "home.ai.claude") }
    }
    /// Which service the Home AI card leads with when it fits only one reading.
    @Published var homeAIFocus: AIUsageFocus {
        didSet { defaults.set(homeAIFocus.rawValue, forKey: "home.ai.focus") }
    }

    /// When each service was last used: its last hook event, or for Claude Code also the last
    /// limits its status line saved. Codex's quota is polled, so its arrival says nothing about use.
    var aiLastUsed: [NotchNotice.Source: Date] {
        var dates = lastAgentEventDates
        if let saved = claudeUsage?.updatedAt { dates[.claude] = max(dates[.claude] ?? saved, saved) }
        return dates
    }

    @objc private func receiveCodexEvent(_ event: Notification) {
        var info: [String: String] = [:]
        for case let (key as String, value as String) in event.userInfo ?? [:] { info[key] = value }
        handleAgentEvent(info)
    }

    /// A turn begins.
    private func begin(_ key: String, source: NotchNotice.Source, project: String?, appID: String?, tty: String?, turn: String?,
                       now: TurnMeter.Instant) {
        var session = AgentSession(id: key, source: source, project: project, animal: animal(for: project ?? key), level: level(of: project),
                                   appID: appID, tty: tty, state: .working, started: .now, lastEvent: .now, meter: TurnMeter(at: now))
        // A late step of the turn before does not give this one its name.
        if turn != nil { session.enter((agentSessions[key] ?? endedTurns[key])?.turn) }
        session.enter(turn)
        endedTurns[key] = nil
        let win = wins.first { $0.id == key }
        if let earlier = agentSessions[key] ?? win?.session {
            // It keeps its place. While it still stands in the field it thinks there too.
            session.inLineSince = earlier.inLineSince ?? earlier.started
            session.shortcuts = earlier.shortcuts
            session.beganInField = win.map { Date.now < $0.turns } ?? true && questPlace(of: key)?.role != .thinker
        }
        session.departure = agentSessions[key].map(\.departure) ?? AgentSession.Departure(from: .tent, at: .now)
        questEvent = QuestEvent.roll()
        agentSessions[key] = session
        setOut(key)
        // Whoever finds the seat by the fire taken thinks in the field, also once it is free.
        if questPlace(of: key)?.role != .thinker { agentSessions[key]?.beganInField = true }
        scheduleAgentSessionExpiry()
    }

    /// The turn begins, asks, goes on or ends.
    private func takeTurnEvent(_ info: [String: String], kind: String, source: NotchNotice.Source, key: String,
                               project: String?, appID: String?, tty: String?, now: TurnMeter.Instant) {
        switch kind {
        case "UserPromptSubmit":
            let turn = info["turn"]
            // Codex does not tell of a subagent's request that was cancelled in its own window.
            let isLeftOver = source == .codex && agentSessions[key]?.isOnlyHelpers == true && pendingApprovals[key] == nil
            if var session = agentSessions[key], !isLeftOver, session.goesOn(with: turn) {
                // A message sent while the agent works, or Claude Code waking it when a subagent is back.
                // Neither ends the turn: one `Stop` follows for all of it.
                for helper in (info["ended"] ?? "").split(separator: ",") { session.apply(.helperStopped(id: String(helper)), at: now) }
                if questPlace(of: key)?.role != .thinker { session.beganInField = true }
                session.goOn(turn: turn, at: now)
                session.lastEvent = .now
                session.project = project ?? session.project
                session.move(to: appID, tty: tty)
                session.animal = animal(for: session.project ?? key)
                session.level = level(of: session.project)
                agentSessions[key] = session
                scheduleAgentSessionExpiry()
            } else {
                begin(key, source: source, project: project, appID: appID, tty: tty, turn: turn, now: now)
            }
        case "PermissionRequest":
            // A turn that began before Boughmate opened is still under way.
            var asking = agentSessions[key] ?? AgentSession(id: key, source: source, project: project,
                                                             animal: animal(for: project ?? key), appID: appID, tty: tty,
                                                             state: .working, started: .now, lastEvent: .now,
                                                             isOnlyHelpers: info["agent"] != nil, meter: TurnMeter(at: now))
            if agentSessions[key] == nil, let win = wins.first(where: { $0.id == key }) { asking.shortcuts = win.session.shortcuts }
            asking.enter(info["turn"])
            // The new request has yet to take the card from one the notch still holds.
            asking.ask(helper: info["agent"], call: info["call"],
                       besideOpen: pendingApprovals[key]?.asker == info["agent"] ?? "", at: now)
            asking.lastEvent = .now
            asking.project = project ?? asking.project
            asking.move(to: appID, tty: tty)
            asking.level = level(of: asking.project)
            agentSessions[key] = asking
            setOut(key)
            scheduleAgentSessionExpiry()
        case "Stop", "Interrupt", "StopFailure", "SessionEnd":
            let helpers = (info["helpers"] ?? "").split(separator: ",").map(String.init)
            if kind == "Stop", !helpers.isEmpty, var session = agentSessions[key] {
                session.awaitHelpers(helpers, at: now)
                session.lastEvent = .now
                agentSessions[key] = session
            } else {
                // Only a finished turn earns a nap; a closed session is gone.
                if kind == "SessionEnd" {
                    rest(nil, id: key)
                    if let index = wins.firstIndex(where: { $0.id == key && $0.closed == nil }) { wins[index].closed = .now }
                } else if kind == "Stop" {
                    // Until now nobody could answer but in the notch, so all of the wait is known.
                    if let pending = pendingApprovals[key] { timeHandedOver(pending, session: key) }
                    if let session = agentSessions[key] { win(session) }
                }
                let ended = agentSessions.removeValue(forKey: key)
                devServers.endTurn(of: key, closes: kind == "SessionEnd")
                endedTurns = endedTurns.filter { Date.now.timeIntervalSince($0.value.lastEvent) < Self.agentSessionTimeout }
                endedTurns[key] = kind == "SessionEnd" ? nil : ended ?? endedTurns[key]
                // Codex does not say which subagents are still out, but one whose request the notch holds is.
                if source == .codex, kind == "Stop", let ended, let pending = pendingApprovals[key], !pending.asker.isEmpty {
                    var left = AgentSession(id: key, source: source, project: ended.project, animal: ended.animal, level: level(of: ended.project),
                                            appID: ended.appID, tty: ended.tty, state: .working, started: ended.started, lastEvent: .now,
                                            isOnlyHelpers: true, meter: TurnMeter(at: now))
                    left.shortcuts = ended.shortcuts
                    left.inLineSince = ended.inLineSince
                    left.ask(helper: pending.asker, call: pending.call, at: now)
                    agentSessions[key] = left
                    setOut(key)
                }
            }
            scheduleAgentSessionExpiry()
        default: break
        }
    }

    /// A hook event, arriving as news or with an approval request.
    func handleAgentEvent(_ info: [String: String]) {
        guard let rawKind = info["kind"] else { return }
        let source = info["source"].flatMap(NotchNotice.Source.init(rawValue:)) ?? .codex
        lastAgentEventDates[source] = .now
        defaults.set(Date.now.timeIntervalSince1970, forKey: "notifications.lastEvent." + source.rawValue)
        let project = info["project"].flatMap { name in
            name.isEmpty || name.count > NotchNotice.projectNameLimit ? nil : name
        }
        let appID = info["app"].flatMap { AgentApp.isValid($0) ? $0 : nil }
        let tty = info["tty"].flatMap { TerminalTab.isValid($0) ? $0 : nil }
        var keepsApproval = false
        if let session = info["session"], !session.isEmpty, session.utf8.count <= 256 {
            let key = source.rawValue + ":" + session, now = turnClock()
            keepingStep { takeTurnEvent(info, kind: rawKind, source: source, key: key, project: project, appID: appID, tty: tty, now: now) }
            if rawKind == "UserPromptSubmit" || rawKind == "Stop" { readTopic(key) }
            if rawKind == "SessionEnd", topics[key] != nil { topics[key] = nil }
            if rawKind == "SessionEnd", contextLeft[key] != nil { contextLeft[key] = nil }
            // Any later event from the session means the approval was answered or is no longer needed,
            // unless a subagent still at work asked, whether the notch or the agent's own window has the question.
            if rawKind == "PermissionRequest" {
                keepsApproval = keepsCard(session: key, from: info["agent"])
            } else {
                var changed = false
                if let pending = pendingApprovals[key],
                   agentSessions[key]?.isWaiting(asker: pending.asker, call: pending.call) != true {
                    passPendingApproval(session: key)
                    changed = true
                }
                keepsApproval = agentSessions[key]?.state == .askedForApproval
                if !keepsApproval, notices.settleApproval(session: key) { changed = true }
                if changed { refreshNotice() }
            }
        }
        guard let id = info["id"], !id.isEmpty, id.utf8.count <= 256,
              let kind = NotchNotice.Kind(hookEvent: rawKind), noticesEnabled(for: source) else { return }
        // The reply, or another agent's request, would take the approval's place. The agent replies again once its subagents are back.
        guard !keepsApproval else { return }
        let folder = info["folder"].flatMap { $0.isEmpty || $0.count > 2 * NotchNotice.projectNameLimit + 1 ? nil : $0 }
        receiveNotice(id: id, kind: kind, source: source, project: project, folder: folder, appID: appID, tty: tty)
    }

    private func refreshNotice() {
        // A request that only the agent's own window can answer does not cover one the notch can.
        if !isTakingApproval {
            var updated = notices
            updated.showAnswerable(Set(pendingApprovals.keys))
            if updated.visible != notices.visible { notices = updated }
        }
        passUnshownApprovals()
        revealAndPosition()
        scheduleNoticeTimeout()
        scheduleNoticeLifetime()
    }

    /// The expanded panel shows news beside it, without a banner.
    private func updateOpensBanners() {
        let opensBanners = automaticNoticeBanner && !isExpanded
        if notices.opensBanners != opensBanners { notices.opensBanners = opensBanners }
    }

    /// Reveals a tucked bar that now has something to show. Tucking and revealing place the panel
    /// themselves, so it is placed here only when neither happened.
    private func revealAndPosition() {
        let wasTucked = isTucked
        updateAutoHide(pointer: NSEvent.mouseLocation)
        if wasTucked == isTucked { positionPanel() }
    }

    private func scheduleNoticeLifetime() {
        noticeLifetimeTask?.cancel()
        noticeLifetimeTask = nil
        guard let oldest = notices.oldestForgettableDate else { return }
        let delay = max(0, oldest.addingTimeInterval(Self.noticeLifetime).timeIntervalSinceNow)
        noticeLifetimeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.notices.forget(arrivedThrough: Date.now.addingTimeInterval(-Self.noticeLifetime))
            self.refreshNotice()
        }
    }

    private func scheduleNoticeTimeout() {
        // A request the notch can still answer stays until it is answered or handed back.
        guard let notice = notices.visible, visiblePendingApproval == nil,
              petWidth > 0 || noticeWidth > 0 || noticeBannerSpace > 0, !isResizingForToggle else {
            noticeTimeout?.cancel()
            noticeTimeout = nil
            return
        }
        let timed = (notice: notice, isOpened: notices.isReviewing, hasBanner: noticeBannerSpace > 0)
        if noticeTimeout != nil, let timedNotice, timedNotice == timed { return }
        noticeTimeout?.cancel()
        timedNotice = timed
        let duration = notices.isReviewing ? 2 - noticeExitRetention : Self.noticeDisplayDuration
        noticeTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.noticeTimeout = nil
            if self.notices.isReviewing {
                self.closeNoticeSummary()
            } else {
                self.notices.expire()
                self.refreshNotice()
            }
        }
    }

    private func closeNoticeSummary() {
        let retention = noticeExitRetention
        if retention > 0, noticeWidth > 0 || noticeBannerSpace > 0 {
            closingNotice = notices.visible
            noticeExitTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(retention)) } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.closingNotice = nil
                self.noticeExitTask = nil
                self.positionPanel()
            }
        }
        notices.expire()
        refreshNotice()
    }

    private func cancelNoticeExit() {
        noticeExitTask?.cancel()
        noticeExitTask = nil
        if closingNotice != nil { closingNotice = nil }
    }

    private var hasCompactTrack = false
    private var isCompactTrackPlaying = false

    var resolvedCompactContent: CompactContent {
        guard compactContent == .automatic else { return compactContent }
        if showsCompactAgents { return .agents }
        return isCompactTrackPlaying ? .music : .status
    }

    /// The fight comes before music and readings; a playing record stays on the left.
    /// Chosen by name it stays, with the camp while nobody works.
    var showsCompactBattle: Bool { resolvedCompactContent == .agents }
    /// The fight and the summary share one row, sized by the same width and thickness.
    var usesStatusRow: Bool { showsCompactBattle || showsStatusSummary }

    private var compactBattleLayout: CompactBattleLayout {
        CompactBattleLayout(cameraWidth: cameraWidth, height: compactStatusBaseHeight)
    }

    var compactBattleWidthRange: ClosedRange<CGFloat> {
        let available = max(cameraWidth, availablePanelWidth - 2 * compactDiscSpace)
        let lower = min(available, compactBattleLayout.minimumWidth)
        return lower...max(lower, min(available, compactBattleLayout.automaticWidth + 220))
    }

    var compactBattleWidth: CGFloat {
        get { (compactBattleLayout.automaticWidth + compactStatusWidthOffset).clamped(to: compactBattleWidthRange) }
        set { compactStatusWidthOffset = newValue.clamped(to: compactBattleWidthRange) - compactBattleLayout.automaticWidth }
    }

    var showsCompactDisc: Bool {
        compactDiscEnabled && (usesStatusRow ? isCompactTrackPlaying : hasCompactTrack)
    }

    var compactDiscDiameter: CGFloat {
        switch resolvedCompactContent {
        // Like the pet on the right, the record fills the bar's row so both sides follow its thickness.
        case .agents, .status, .aiUsage:
            min(Self.compactSideMaximum, compactStatusBaseHeight)
        case .none:
            min(Self.compactSideMaximum, thickness)
        case .automatic, .music:
            Self.compactDiscBackgroundSize
        }
    }

    var compactDiscGap: CGFloat { max(4, min(Self.compactDiscGap, compactDiscDiameter / 4)) }

    /// The room the circles left of the bar take.
    var compactDiscSpace: CGFloat {
        isExpanded ? 0 : CGFloat(compactLeadingCount) * (compactDiscDiameter + compactDiscGap)
    }

    /// The circles, and then the pet or the badge if it gave way to the left.
    var leadingSpace: CGFloat { compactDiscSpace + (companionSide == .left ? petWidth + noticeWidth : 0) }

    var showsCompactTimer: Bool { countdown.timer.isActive }
    var showsCompactAgents: Bool { compactAgentsEnabled && (!agentSessions.isEmpty || !wins.isEmpty) }
    var showsCompactAgentCircle: Bool { showsCompactAgents && !showsCompactBattle }
    var showsCompactKeepAwake: Bool { compactKeepAwakeEnabled && keepAwake.isOn }
    var showsCompactMeeting: Bool { meetingReminder != nil }
    var showsCompactShelf: Bool { compactShelfEnabled && !shelf.items.isEmpty }
    var showsCompactDevServers: Bool { !devServers.forgotten.isEmpty }
    var showsCompactLeading: Bool { compactLeadingCount > 0 }
    private var compactLeadingCount: Int {
        (showsCompactShelf ? 1 : 0) + (showsCompactKeepAwake ? 1 : 0) + (showsCompactMeeting ? 1 : 0) + (showsCompactAgentCircle ? 1 : 0)
            + (showsCompactTimer ? 1 : 0)
            + (showsCompactDisc ? 1 : 0)
            + (showsCompactDevServers ? 1 : 0)
    }

    // MARK: Timer

    /// The countdown, observed by the views that show it.
    let countdown: TimerModel
    /// Keeps the Mac awake for a while, from the menu bar.
    let keepAwake = KeepAwake()
    /// The camera on the Mirror page, running only while that page is on screen.
    let mirror = CameraMirror()
    /// The dev servers, for their page and for the circle left of the collapsed bar.
    let devServers = DevServers()

    // MARK: File shelf

    /// Files dropped on the notch to pick up again later.
    let shelf: FileShelf
    /// A drag with files is over the panel.
    @Published private(set) var isFileDragOver = false
    /// The tab to return to when the panel opened only to take a drop, which closes it again.
    private var tabBeforeFileDrag: NotchTab?
    private var fileDragTask: Task<Void, Never>?
    /// Long enough to ride out the panel resizing under the pointer as it opens.
    static let fileDragExitDelay: TimeInterval = 0.4
    /// Long enough to see the files land before a panel opened by the drag closes again.
    static let fileDropLinger: TimeInterval = 1.2

    /// How far below the top of the screen a file drag opens the shelf. A drag held at the very
    /// top opens Mission Control's Spaces instead, so the shelf opens on the way up and the files
    /// are dropped on the open page, clear of the edge.
    static let fileDragApproachDepth: CGFloat = 160
    private var fileDragMonitors: [Any] = []
    /// The drag pasteboard as the mouse button went down: a different count while dragging means
    /// something is being dragged, which is read once per drag to see whether it holds files.
    private var dragPasteboardCount = 0
    private var dragCarriesFiles: Bool?

    /// A drag with files entered or left the panel. Entering opens the shelf, so the files can be
    /// seen landing; when the panel opened only for the drag, leaving without a drop closes it.
    func fileDragChanged(_ isOver: Bool) {
        isFileDragOver = isOver
        if isOver {
            openForFileDrag()
        } else if tabBeforeFileDrag != nil, fileDragTask == nil {
            // A drop's longer wait, set as the button came up, is not cut short.
            closeAfterFileDrag(in: Self.fileDragExitDelay)
        }
    }

    private func openForFileDrag() {
        fileDragTask?.cancel()
        fileDragTask = nil
        guard selectedTab != .shelf || !isExpanded else { return }
        if !isExpanded { tabBeforeFileDrag = selectedTab }
        open(.shelf)
    }

    /// The area under the notch where a file drag opens the shelf: as wide as the open page and
    /// reaching `fileDragApproachDepth` down from the top of the screen.
    var fileDragApproachZone: NSRect? {
        // A tucked panel is above its screen, where `panel.screen` is nil or the display above.
        guard let panel, let screen = currentScreen else { return nil }
        let width = max(panel.frame.width, NotchShelfView.width) + 80
        return NSRect(x: panel.frame.midX - width / 2, y: screen.frame.maxY - Self.fileDragApproachDepth,
                      width: width, height: Self.fileDragApproachDepth)
    }

    /// Watches the mouse only while a button is held, so nothing runs between drags. Mouse events
    /// from other apps need no permission.
    private func startWatchingFileDrags() {
        let press = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self else { return }
            self.dragPasteboardCount = NSPasteboard(name: .drag).changeCount
            self.dragCarriesFiles = nil
        }
        let drag = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            self?.followFileDrag(to: NSEvent.mouseLocation)
        }
        let release = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            guard let self else { return }
            self.dragCarriesFiles = nil
            if self.tabBeforeFileDrag != nil { self.closeAfterFileDrag(in: Self.fileDropLinger) }
        }
        fileDragMonitors = [press, drag, release].compactMap { $0 }
    }

    private func followFileDrag(to pointer: NSPoint) {
        if dragCarriesFiles == nil {
            let pasteboard = NSPasteboard(name: .drag)
            guard pasteboard.changeCount != dragPasteboardCount else { return }
            dragCarriesFiles = pasteboard.canReadObject(forClasses: [NSURL.self],
                                                        options: [.urlReadingFileURLsOnly: true])
        }
        if dragCarriesFiles == true { fileDragMoved(to: pointer) }
    }

    func fileDragMoved(to pointer: NSPoint) {
        guard let zone = fileDragApproachZone else { return }
        if zone.contains(pointer) {
            openForFileDrag()
        } else if tabBeforeFileDrag != nil, fileDragTask == nil, panel?.frame.contains(pointer) != true {
            closeAfterFileDrag(in: Self.fileDragExitDelay)
        }
    }

    /// Puts dropped files on the shelf, and closes a panel the drag opened once they have landed.
    func receiveDroppedFiles(_ urls: [URL]) {
        isFileDragOver = false
        shelf.add(urls)
        if tabBeforeFileDrag != nil { closeAfterFileDrag(in: Self.fileDropLinger) }
    }

    private func closeAfterFileDrag(in delay: TimeInterval) {
        fileDragTask?.cancel()
        fileDragTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !self.isFileDragOver, let tab = self.tabBeforeFileDrag else { return }
            self.fileDragTask = nil
            // The pointer stayed on the panel, perhaps to use the files: it closes once it leaves.
            // A drag still under way near the notch keeps it open too.
            let pointer = NSEvent.mouseLocation
            if self.panel?.frame.contains(pointer) == true { return }
            if NSEvent.pressedMouseButtons & 1 != 0, self.fileDragApproachZone?.contains(pointer) == true { return }
            self.tabBeforeFileDrag = nil
            guard self.isExpanded else { return }
            self.setExpanded(false)
            self.selectedTab = tab
        }
    }

    /// Opening or closing the panel some other way leaves it as the person set it.
    private func forgetFileDrag() {
        fileDragTask?.cancel()
        fileDragTask = nil
        tabBeforeFileDrag = nil
    }

    /// The coming events, read once a calendar view appears, or at launch for the reminder.
    let calendarModel: CalendarModel

    // MARK: Meeting reminder

    private static let meetingReminderKey = "calendar.meetingReminder"
    /// The IDs of the last events announced, newest last. Earlier versions kept a single ID here.
    private static let remindedEventKey = "calendar.remindedEvent"
    private static let remindedEventLimit = 20
    private static let meetingReminderLeadKey = "calendar.meetingReminderLead"
    /// How long the banner under the bar stays before the badge beside it carries on alone.
    static let eventBannerDuration: TimeInterval = 30

    @Published var meetingReminderEnabled: Bool {
        didSet {
            guard meetingReminderEnabled != oldValue else { return }
            defaults.set(meetingReminderEnabled, forKey: Self.meetingReminderKey)
            // Only an existing grant is used here; this never asks for access.
            if meetingReminderEnabled && CalendarModel.currentAccess() == .granted { calendarModel.activate() }
            updateMeetingReminder()
        }
    }
    /// Minutes before an event's start that the reminder comes, one of `MeetingReminder.leadChoices`.
    @Published var meetingReminderLead: Int {
        didSet {
            guard meetingReminderLead != oldValue else { return }
            defaults.set(meetingReminderLead, forKey: Self.meetingReminderLeadKey)
            updateMeetingReminder()
        }
    }
    /// The event shown beside the bar, from the lead before its start until five minutes after.
    @Published private(set) var meetingReminder: CalendarEvent?
    /// The event announced in the banner under the bar, for its first half minute.
    @Published private(set) var meetingBanner: CalendarEvent?
    private var meetingReminderTask: Task<Void, Never>?
    private var meetingBannerTask: Task<Void, Never>?

    private var remindedEvents: [String] {
        defaults.stringArray(forKey: Self.remindedEventKey)
            ?? defaults.string(forKey: Self.remindedEventKey).map { [$0] } ?? []
    }

    /// Shows or drops the badge for the current moment, then sleeps until the next time it can
    /// change. The agenda reloading or the Mac waking calls this again.
    func updateMeetingReminder(now: Date = .now) {
        meetingReminderTask?.cancel()
        meetingReminderTask = nil
        let agenda = meetingReminderEnabled && calendarModel.access == .granted ? calendarModel.agenda : CalendarAgenda()
        let lead = TimeInterval(meetingReminderLead * 60)
        let event = MeetingReminder.event(in: agenda, at: now, lead: lead)
        if event != meetingReminder {
            let hadBadge = meetingReminder != nil
            let isNew = event != nil && event?.id != meetingReminder?.id
            meetingReminder = event
            // One chime and banner per event, kept across relaunches; one already under way stays quiet.
            if isNew, let event, MeetingReminder.alerts(event, at: now),
               !remindedEvents.contains(event.id) {
                // More than one is kept, since an event can lead again after another took over.
                defaults.set(Array((remindedEvents + [event.id]).suffix(Self.remindedEventLimit)), forKey: Self.remindedEventKey)
                sounds.play(.meeting)
                showMeetingBanner(event)
            } else if hadBadge != (event != nil) && !isExpanded {
                updatePanelSize()
            }
        }
        // A banner whose event was moved, deleted or switched off goes with it; one whose details
        // changed shows them.
        if let banner = meetingBanner, banner.id != event?.id { dismissMeetingBanner() }
        else if meetingBanner != nil, meetingBanner != event { meetingBanner = event }
        guard let next = MeetingReminder.nextChange(in: agenda, after: now, lead: lead) else { return }
        meetingReminderTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(next.timeIntervalSinceNow), clock: .continuous) } catch { return }
            guard !Task.isCancelled else { return }
            self?.updateMeetingReminder()
        }
    }

    /// Clicking the meeting beside the bar opens the Calendar page.
    func showCalendar() {
        dismissMeetingBanner()
        open(.calendar)
    }

    /// Shows the banner under the collapsed bar, revealing a tucked bar, for half a minute.
    private func showMeetingBanner(_ event: CalendarEvent) {
        meetingBannerTask?.cancel()
        meetingBanner = event
        revealAndPosition()
        meetingBannerTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Self.eventBannerDuration)) } catch { return }
            self?.dismissMeetingBanner()
        }
    }

    /// Puts the banner away; the badge beside the bar stays until five minutes after the start.
    func dismissMeetingBanner() {
        meetingBannerTask?.cancel()
        meetingBannerTask = nil
        guard meetingBanner != nil else { return }
        meetingBanner = nil
        revealAndPosition()
    }

    /// Joins from the banner, which then goes away.
    func joinMeetingFromBanner(_ meeting: MeetingLink) {
        calendarModel.join(meeting)
        dismissMeetingBanner()
    }

    /// Clicking the countdown beside the bar opens its page; a finished one is dismissed on the way.
    func showTimer() {
        acknowledgeTimer()
        open(.timer)
    }

    // MARK: Timer banner

    /// Whether the banner that says time is up is due, for the first half minute.
    @Published private(set) var timerBannerIsDue = false
    private var timerBannerTask: Task<Void, Never>?

    /// A meeting about to start goes first, and so does a request the notch can answer, since the
    /// agent waits only so long. The bell beside the bar shows meanwhile.
    var showsTimerBanner: Bool { timerBannerIsDue && meetingBanner == nil && visiblePendingApproval == nil }

    /// A chime alone is missed when it plays in headphones nobody wears, so the bar says it too.
    private func showTimerBanner() {
        timerBannerTask?.cancel()
        timerBannerIsDue = true
        revealAndPosition()
        timerBannerTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Self.eventBannerDuration)) } catch { return }
            self?.hideTimerBanner()
        }
    }

    private func hideTimerBanner() {
        timerBannerTask?.cancel()
        timerBannerTask = nil
        guard timerBannerIsDue else { return }
        timerBannerIsDue = false
        revealAndPosition()
    }

    /// Clicking the banner puts it away, and the bell of a plain timer with it.
    func dismissTimerBanner() {
        acknowledgeTimer()
        hideTimerBanner()
    }

    /// Clears a finished plain timer. A finished focus stays, to offer the break or the next focus.
    private func acknowledgeTimer() {
        if countdown.timer.state == .finished, countdown.timer.focus == nil { countdown.reset() }
    }

    /// Opens the panel on one page, as clicking the record or the countdown beside the bar does.
    func open(_ tab: NotchTab) {
        selectedTab = tab
        if !isExpanded {
            hoverTask?.cancel()
            setExpanded(true)
        }
    }

    var showsCompactMusicText: Bool {
        hasCompactTrack && resolvedCompactContent == .music
    }

    var showsCompactMusicBesideCamera: Bool {
        showsCompactMusicText && cameraWidth > 0 &&
            fullCollapsedWidth >= cameraWidth + 2 * Self.minimumCompactMusicSideWidth
    }

    @Published private(set) var compactStatusMetrics: [CompactStatusMetric]

    var compactAIReadings: CompactAIReadings {
        CompactAIReadings(codex: codexSnapshot?.windows ?? [], claude: claudeUsage?.windows ?? [])
    }

    /// When a Claude Code window resets, so the summary redraws then and drops the stale reading.
    var compactAIResetDates: [Date] {
        (claudeUsage?.windows ?? []).compactMap { $0.resetsAt.map(Date.init(timeIntervalSince1970:)) }
            .filter { $0 > .now }
    }

    /// Codex is asked for its quota only while the collapsed summary shows it and someone can read it.
    var compactCodexRefreshInterval: Int? {
        displayedCompactMetrics.contains(.codex) ? visibleCodexRefreshInterval : nil
    }

    /// How often anything showing Codex's quota asks for it, or nil while no one can see it.
    var visibleCodexRefreshInterval: Int? { isPanelInSight ? codexRefreshMinutes : nil }

    var hasStatusPreview: Bool { [.automatic, .status, .aiUsage].contains(compactContent) }

    /// The status and AI quota summaries share one layout, sized by the same width and thickness.
    var showsStatusSummary: Bool { resolvedCompactContent == .status || resolvedCompactContent == .aiUsage }

    /// What the collapsed summary shows: the chosen Status metrics, or both AI quotas.
    var displayedCompactMetrics: [CompactStatusMetric] {
        compactContent == .aiUsage ? [.codex, .claude] : compactStatusMetrics
    }

    var configuredMusicPreviewWidth: CGFloat {
        let automaticWidth = cameraWidth > 0 ? cameraWidth + 2 * Self.compactMusicSideWidth : 220
        return min(availablePanelWidth, automaticWidth + widthAdjustment)
    }

    /// The music bar Settings sizes and previews, whatever the bar shows now.
    var configuredMusicLayout: CompactMusicLayout {
        CompactMusicLayout(cameraInset: cameraInset, besideCamera: cameraWidth > 0 &&
            configuredMusicPreviewWidth >= cameraWidth + 2 * Self.minimumCompactMusicSideWidth)
    }

    /// The thickness the music bar is drawn at. `thickness` is shared with the empty bar, which can
    /// be thinner, so it is written only when this changes.
    var musicThickness: Double {
        get { configuredMusicLayout.drawnThickness(thickness) }
        set { if newValue != musicThickness { thickness = newValue } }
    }

    private var musicThicknessIsDefault: Bool {
        musicThickness == configuredMusicLayout.drawnThickness(Self.defaultThickness)
    }

    var musicSizeIsDefault: Bool { widthAdjustment == 0 && musicThicknessIsDefault }

    func resetMusicSize() {
        widthAdjustment = 0
        if !musicThicknessIsDefault { thickness = Self.defaultThickness }
    }

    var compactStatusLayout: CompactStatusLayout {
        CompactStatusLayout(metrics: displayedCompactMetrics, cameraWidth: cameraWidth)
    }

    var compactStatusBaseHeight: CGFloat {
        compactStatusLayout.hasCamera ? cameraInset : compactStatusHeight
    }

    var compactStatusRevealHeight: CGFloat {
        compactStatusHeight + 2 * CompactStatusPreview.supplementalPadding
    }

    @Published private(set) var showsSupplementalStatus = false
    var animatesWindow: Bool { motion != .off && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Whether the sidebar's highlight slides to the current page, or is simply there.
    private(set) var slidesToPage = false
    func turnPage(to page: SettingsCategory, slides: Bool = true) {
        guard page != settingsCategory else { return }
        slidesToPage = slides && animatesWindow
        settingsCategory = page
    }
    private var supplementalStatusMotion: TimeInterval {
        motion == .off || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
    }
    private var supplementalStatusClosingUntil: ContinuousClock.Instant?

    /// Hovering can do one thing: with it set to open the panel, the panel shows the other metrics.
    var hoverShowsSupplementalStatus: Bool { trigger != .hover }

    private var canShowSupplementalStatus: Bool {
        hoverShowsSupplementalStatus && !isExpanded && !isTucked && showsStatusSummary &&
            cameraWidth > 0 && displayedCompactMetrics.count > 2
    }

    private var automaticStatusWidth: CGFloat { compactStatusLayout.automaticWidth }

    var compactStatusWidthRange: ClosedRange<CGFloat> { compactStatusWidthRange(for: compactStatusLayout) }

    func compactStatusWidthRange(for layout: CompactStatusLayout) -> ClosedRange<CGFloat> {
        let available = max(cameraWidth, availablePanelWidth - 2 * compactDiscSpace)
        let lower = min(available, layout.minimumWidth)
        return lower...max(lower, min(available, layout.automaticWidth + 220))
    }

    /// The summary width for a set of metrics with the user's width adjustment, so the Status
    /// page can preview its own metrics while the bar shows the AI quotas.
    func compactStatusWidth(for layout: CompactStatusLayout) -> CGFloat {
        let range = compactStatusWidthRange(for: layout)
        return (layout.automaticWidth + compactStatusWidthOffset).clamped(to: range)
    }

    var compactStatusWidth: CGFloat {
        get { compactStatusWidth(for: compactStatusLayout) }
        set {
            compactStatusWidthOffset = newValue.clamped(to: compactStatusWidthRange) - automaticStatusWidth
        }
    }

    @Published private var availablePanelWidth: CGFloat = 1000
    @Published private var compactStatusWidthOffset: CGFloat {
        didSet {
            guard compactStatusWidthOffset != oldValue else { return }
            defaults.set(compactStatusWidthOffset, forKey: Self.compactStatusWidthOffsetKey)
            if !isExpanded && usesStatusRow { updatePanelSize() }
        }
    }

    var compactStatusHeightRange: ClosedRange<CGFloat> { Self.compactStatusHeightRange }

    var compactStatusHeight: CGFloat {
        get { statusHeightPreference }
        set { statusHeightPreference = newValue.clamped(to: compactStatusHeightRange) }
    }

    @Published private var statusHeightPreference: CGFloat {
        didSet {
            guard statusHeightPreference != oldValue else { return }
            defaults.set(statusHeightPreference, forKey: Self.compactStatusHeightKey)
            if !isExpanded && usesStatusRow { updatePanelSize() }
        }
    }

    func resetCompactStatusSize() {
        compactStatusWidthOffset = 0
        statusHeightPreference = Self.defaultCompactStatusHeight
    }

    var compactStatusSizeIsDefault: Bool {
        compactStatusWidthOffset == 0 && statusHeightPreference == Self.defaultCompactStatusHeight
    }

    func setCompactStatusMetric(_ metric: CompactStatusMetric, enabled: Bool) {
        var ordered = compactStatusMetrics.filter { $0 != metric }
        if enabled {
            guard !compactStatusMetrics.contains(metric) else { return }
            ordered.append(metric)
        }
        saveCompactStatusMetrics(ordered)
    }

    @discardableResult
    func swapCompactStatusMetrics(_ source: CompactStatusMetric, _ target: CompactStatusMetric) -> Bool {
        guard source != target,
              let from = compactStatusMetrics.firstIndex(of: source),
              let to = compactStatusMetrics.firstIndex(of: target) else { return false }
        var ordered = compactStatusMetrics
        ordered.swapAt(from, to)
        saveCompactStatusMetrics(ordered)
        return true
    }

    private func saveCompactStatusMetrics(_ ordered: [CompactStatusMetric]) {
        guard !ordered.isEmpty, ordered != compactStatusMetrics else { return }
        compactStatusMetrics = ordered
        defaults.set(ordered.map(\.rawValue), forKey: Self.compactStatusMetricsKey)
        updatePanelObservation()
        if !isExpanded && showsStatusSummary { updatePanelSize() }
    }

    var showsCompactText: Bool { usesStatusRow || showsCompactMusicText }

    private var observesCompactMusic: Bool {
        compactDiscEnabled || compactContent == .automatic || compactContent == .music
    }

    @Published var compactContent: CompactContent {
        didSet {
            guard compactContent != oldValue else { return }
            defaults.set(compactContent.rawValue, forKey: Self.compactContentKey)
            updatePanelObservation()
            updatePanelSize()
        }
    }
    @Published var compactMusicPreview: CompactMusicPreview {
        didSet {
            guard compactMusicPreview != oldValue else { return }
            defaults.set(compactMusicPreview.rawValue, forKey: Self.compactMusicPreviewKey)
        }
    }

    @Published var compactLyricsPlacement: CompactLyricsPlacement {
        didSet {
            guard compactLyricsPlacement != oldValue else { return }
            defaults.set(compactLyricsPlacement.rawValue, forKey: Self.compactLyricsPlacementKey)
            if !isResizingForToggle { positionPanel() }
        }
    }

    var showsLyricsBelowNotch: Bool {
        compactLyricsPlacement == .belowNotch && lyricsEnabled && !isExpanded &&
            !isTucked && !isResizingForToggle && isCompactTrackPlaying && lyrics.lyrics != nil
    }

    @Published var compactDiscEnabled: Bool {
        didSet {
            guard compactDiscEnabled != oldValue else { return }
            defaults.set(compactDiscEnabled, forKey: "notch.compactDiscEnabled")
            updatePanelObservation()
            updatePanelSize()
        }
    }
    /// Shows a tray left of the collapsed bar while files are on the shelf.
    @Published var compactShelfEnabled: Bool {
        didSet {
            guard compactShelfEnabled != oldValue else { return }
            defaults.set(compactShelfEnabled, forKey: "notch.compactShelfEnabled")
            updatePanelSize()
        }
    }
    /// Shows the cup left of the collapsed bar while the Mac is kept awake.
    @Published var compactKeepAwakeEnabled: Bool {
        didSet {
            guard compactKeepAwakeEnabled != oldValue else { return }
            defaults.set(compactKeepAwakeEnabled, forKey: "notch.compactKeepAwakeEnabled")
            updatePanelSize()
        }
    }
    /// Which servers that agents left running show as a count left of the collapsed bar.
    @Published var compactDevServers: DevServerReminder {
        didSet {
            guard compactDevServers != oldValue else { return }
            defaults.set(compactDevServers.rawValue, forKey: Self.compactDevServersKey)
            devServers.reminder = compactDevServers
            updatePanelObservation()
        }
    }
    private static let compactDevServersKey = "notch.compactDevServers"
    @Published private(set) var pinnedApps: [NotchTab]
    @Published var isEditingHome = false {
        didSet {
            guard isEditingHome != oldValue else { return }
            // Done shows this key, so it has to work without the Accessibility permission too.
            if isEditingHome {
                registerEscape()
            } else if !holdsPanelKeys {
                hotKeys?.unregister(id: Self.escapeHotKeyID)
            }
            if !isEditingHome {
                isShowingCardGallery = false
                homeLayout.removeLeadingEmptyRows()
                homeLayoutUndoStack.removeAll()
            }
            if isExpanded && selectedTab == .home { positionPanel() }
        }
    }
    @Published var isShowingCardGallery = false {
        didSet {
            guard isShowingCardGallery != oldValue, isExpanded, selectedTab == .home else { return }
            updatePanelObservation()
            positionPanel()
        }
    }
    /// Layouts from before each change made while editing Home, newest last, so Undo can step back.
    /// The history ends with the editing session.
    @Published private(set) var homeLayoutUndoStack: [HomeLayout] = []
    private static let homeLayoutUndoLimit = 30
    private var isUndoingHomeLayout = false

    func undoHomeLayoutChange() {
        guard let previous = homeLayoutUndoStack.popLast() else { return }
        isUndoingHomeLayout = true
        homeLayout = previous
        isUndoingHomeLayout = false
    }

    @Published var homeLayout: HomeLayout {
        didSet {
            guard homeLayout != oldValue else { return }
            if isEditingHome && !isUndoingHomeLayout {
                homeLayoutUndoStack.append(oldValue)
                if homeLayoutUndoStack.count > Self.homeLayoutUndoLimit { homeLayoutUndoStack.removeFirst() }
            }
            if let data = try? JSONEncoder().encode(homeLayout) {
                defaults.set(data, forKey: Self.homeLayoutKey)
            }
            updatePanelObservation()
            if isExpanded && selectedTab == .home { positionPanel() }
        }
    }
    @Published var selectedTab: NotchTab = .home {
        didSet {
            guard selectedTab != oldValue else { return }
            if selectedTab == .mirror { tabBeforeMirror = oldValue }
            isEditingHome = false
            updatePanelObservation()
            showsAllAgents = false
            showsQuestLog = false
            if isExpanded, selectedTab == .agents { refreshHookStates() }
            if isExpanded && !isResizingForToggle {
                positionPanel(duration: tabTransitionDuration, timing: .easeInEaseOut)
            }
        }
    }
    /// The page collapsing returns to from the Mirror, so opening the panel later, even by
    /// hovering, never turns the camera on: only choosing the Mirror does.
    private var tabBeforeMirror: NotchTab = .home
    var tabTransitionDuration: TimeInterval {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : motion.duration(expanding: false)
    }

    @Published var lyricsEnabled: Bool {
        didSet {
            guard lyricsEnabled != oldValue else { return }
            defaults.set(lyricsEnabled, forKey: Self.lyricsPreferenceKey)
            updatePanelObservation()
            if !isResizingForToggle && ((isExpanded && selectedTab == .music) || compactLyricsPlacement == .belowNotch) {
                positionPanel()
            }
        }
    }
    /// Automatic names the screen it picked; with a display chosen, that name is not its pick.
    var automaticDisplayTitle: String {
        guard preferredDisplayID == nil, let activeDisplayName else { return settingsLanguage.text("自動") }
        return settingsLanguage.format("自動（%@）", activeDisplayName)
    }
    @Published var preferredDisplayID: String? {
        didSet {
            guard preferredDisplayID != oldValue else { return }
            defaults.set(preferredDisplayID, forKey: "notch.preferredDisplayID")
            displayID = nil
            updatePanelSize()
            updateFullScreenState()
        }
    }
    @Published var widthAdjustment: Double {
        didSet {
            defaults.set(widthAdjustment, forKey: "notch.widthAdjustment")
            updatePanelSize()
        }
    }
    @Published var thickness: Double {
        didSet {
            defaults.set(thickness, forKey: "notch.thickness")
            updatePanelSize()
        }
    }
    @Published var trigger: NotchTrigger {
        didSet {
            defaults.set(trigger.rawValue, forKey: "notch.trigger")
            hoverTask?.cancel()
        }
    }
    @Published var motion: NotchMotion {
        didSet { defaults.set(motion.rawValue, forKey: "notch.motion") }
    }
    @Published var lyricTransition: LyricTransition {
        didSet { defaults.set(lyricTransition.rawValue, forKey: "notch.lyricTransition") }
    }
    @Published var backgroundTheme: NotchBackgroundTheme {
        didSet {
            defaults.set(backgroundTheme.rawValue, forKey: "notch.backgroundTheme")
            if backgroundTheme != oldValue { peek() }
        }
    }
    @Published var playbackTheme: PlaybackTheme {
        didSet { defaults.set(playbackTheme.rawValue, forKey: "notch.playbackTheme") }
    }
    @Published var hoverDelay: Double {
        didSet {
            defaults.set(hoverDelay, forKey: "notch.hoverDelay")
            hoverTask?.cancel()
        }
    }
    /// Keeps the collapsed notch tucked against the top edge until the pointer reaches it.
    @Published var autoHide: Bool {
        didSet {
            guard autoHide != oldValue else { return }
            defaults.set(autoHide, forKey: Self.autoHideKey)
            updateRevealMonitors()
            updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        }
    }
    /// Tucks the notch away while a full-screen app or video covers its display, as auto-hide does.
    @Published var hidesInFullScreen: Bool {
        didSet {
            guard hidesInFullScreen != oldValue else { return }
            defaults.set(hidesInFullScreen, forKey: Self.hidesInFullScreenKey)
            updateFullScreenState()
        }
    }
    @Published private(set) var isFullScreenActive = false
    private static let hidesInFullScreenKey = "notch.hideInFullScreen"
    private var fullScreenCheck: Task<Void, Never>?
    private var tucksForFullScreen: Bool { hidesInFullScreen && isFullScreenActive }

    @objc private func activeSpaceChanged(_ notification: Notification) {
        // Another app's menus can take the room of some icons.
        menuBarIcons.lookSoon()
        // The window list settles after the space animation, so look again once it ends.
        updateFullScreenState()
        fullScreenCheck?.cancel()
        fullScreenCheck = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            self?.updateFullScreenState()
        }
    }

    func updateFullScreenState() {
        let active = hidesInFullScreen && currentScreen.map { FullScreenDetector.isFullScreen(on: $0) } == true
        guard active != isFullScreenActive else { return }
        isFullScreenActive = active
        updateRevealMonitors()
        updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
    }

    // MARK: Menu bar icons

    let menuBarIcons = MenuBarIcons()
    /// Observed by Settings on its own.
    let menuBarTuck: MenuBarTuck
    /// The collapsed bar gives way to the menu bar icons on its right. While it is off nothing reads them.
    @Published var avoidsMenuBarIcons: Bool {
        didSet {
            guard avoidsMenuBarIcons != oldValue else { return }
            defaults.set(avoidsMenuBarIcons, forKey: Self.avoidsMenuBarIconsKey)
            updatePanelObservation()
            updatePanelSize()
        }
    }
    private static let avoidsMenuBarIconsKey = "notch.avoidsMenuBarIcons"
    /// Between the bar and the first icon.
    static let menuBarIconGap: CGFloat = 6
    /// Where the bar was last placed, which tells whether another look at the icons changes anything.
    private var barSpot: (display: CGRect, edge: CGFloat, firstIcon: CGFloat?)?

    private func menuBarIconsLooked() {
        guard let barSpot, !isExpanded, !isResizingForToggle,
              menuBarIcons.firstIcon(on: barSpot.display, rightOf: barSpot.edge) != barSpot.firstIcon else { return }
        positionPanel()
    }

    /// The narrowest the collapsed bar gets for the icons: its content's minimum, and never less than the notch.
    private var minimumCollapsedWidth: CGFloat {
        if showsCompactBattle { return compactBattleWidthRange.lowerBound }
        if showsStatusSummary { return compactStatusWidthRange.lowerBound }
        if cameraWidth > 0 {
            return cameraWidth + (showsCompactMusicBesideCamera ? 2 * Self.tightCompactMusicSideWidth : 0)
        }
        return showsCompactMusicText ? Self.minimumCompactMusicSideWidth : 148 + Self.widthRange.lowerBound
    }

    /// Opens and closes the panel from any app. When it opens the panel, Esc and ⌘1–⌘9 work in the
    /// panel too; opening it by pointer leaves those keys to the frontmost app.
    @Published var panelShortcut: PanelShortcut {
        didSet {
            guard panelShortcut != oldValue else { return }
            defaults.set(panelShortcut.rawValue, forKey: Self.panelShortcutKey)
            registerPanelShortcut()
        }
    }
    @Published private(set) var panelShortcutFailed = false
    private static let panelShortcutKey = "notch.shortcut"
    private var hotKeys: GlobalHotKeys?
    private static let toggleHotKeyID: UInt32 = 1
    private static let escapeHotKeyID: UInt32 = 2
    /// ⌘1–⌘8 reach the tabs in order and ⌘9 the last one, App Manager, as in a browser: with every
    /// app pinned the selector holds more tabs than there are digits.
    private static let tabKeyCodes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
                                      kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    private static let tabHotKeyIDs = tabKeyCodes.indices.map { UInt32(11 + $0) }

    /// The tabs in the expanded panel's selector, in order.
    var selectorTabs: [NotchTab] { [.home] + pinnedApps + [.appManager] }

    private func registerPanelShortcut() {
        guard let hotKeys else { return }
        hotKeys.unregister(id: Self.toggleHotKeyID)
        guard let key = panelShortcut.key else {
            panelShortcutFailed = false
            return
        }
        panelShortcutFailed = !hotKeys.register(id: Self.toggleHotKeyID, code: key.code, modifiers: key.modifiers) {
            [weak self] in self?.toggleFromKeyboard()
        }
    }

    private func toggleFromKeyboard() {
        if isExpanded {
            setExpanded(false)
            return
        }
        hoverTask?.cancel()
        setExpanded(true)
        guard let hotKeys else { return }
        holdsPanelKeys = true
        registerEscape()
        for (index, id) in Self.tabHotKeyIDs.enumerated() {
            hotKeys.register(id: id, code: Self.tabKeyCodes[index], modifiers: cmdKey) { [weak self] in
                guard let self else { return }
                let tabs = self.selectorTabs
                if index == Self.tabKeyCodes.count - 1, let last = tabs.last {
                    self.selectedTab = last
                } else if index < tabs.count {
                    self.selectedTab = tabs[index]
                }
            }
        }
    }

    /// Whether the panel was opened from the keyboard and keeps its keys until it closes.
    private var holdsPanelKeys = false

    private func registerEscape() {
        hotKeys?.register(id: Self.escapeHotKeyID, code: kVK_Escape, modifiers: 0) { [weak self] in self?.handleEscape() }
    }

    private func releasePanelKeys() {
        holdsPanelKeys = false
        hotKeys?.unregister(id: Self.escapeHotKeyID)
        Self.tabHotKeyIDs.forEach { hotKeys?.unregister(id: $0) }
    }

    @Published private(set) var isTucked = false
    static let tuckDelay: TimeInterval = 0.4
    static let peekDuration: TimeInterval = 1.5
    private static let autoHideKey = "notch.autoHide"
    private var revealMonitors: [Any] = []
    private var tuckTask: Task<Void, Never>?
    private var revealedFrame: NSRect = .zero
    private var revealHotZone: NSRect = .zero

    let lyrics = LyricsPlayback()
    let systemStatus = SystemStatus()
    let fanControl: FanControl
    /// The first-launch checklist, login item and updates, observed by Settings on its own.
    let setup: AppSetup
    private let defaults: UserDefaults
    /// Checks set one that is never shown, to follow its frame without covering the screen.
    var panel: NotchPanel?
    private var belowNotchLyricsPanel: NSPanel?
    private var settingsWindow: NSWindow?
    private(set) var statusMenu: StatusMenu?
    private var displayID: NSNumber?
    private var displayOptionsByNumber: [NSNumber: DisplayOption] = [:]
    private var hoverTask: Task<Void, Never>?
    private var toggleTransition: Task<Void, Never>?
    private var dismissalMonitors: [Any] = []

    init(defaults: UserDefaults = .standard, buildRevision: String? = nil, fanControl: FanControl? = nil) {
        self.fanControl = fanControl ?? FanControl()
        setup = AppSetup(defaults: defaults, buildRevision: buildRevision)
        menuBarTuck = MenuBarTuck(defaults: defaults)
        let savedApps = defaults.stringArray(forKey: Self.pinnedAppsKey)
        pinnedApps = savedApps.map { names in NotchTab.apps.filter { names.contains($0.rawValue) } }
            ?? NotchTab.defaultPinnedApps
        homeShowsCodex = defaults.object(forKey: "home.ai.codex") as? Bool ?? true
        countdown = TimerModel(defaults: defaults)
        calendarModel = CalendarModel(defaults: defaults)
        shelf = FileShelf(defaults: defaults)
        homeShowsClaude = defaults.object(forKey: "home.ai.claude") as? Bool ?? true
        homeAIFocus = AIUsageFocus(rawValue: defaults.string(forKey: "home.ai.focus") ?? "") ?? .recent
        meetingReminderEnabled = defaults.object(forKey: Self.meetingReminderKey) as? Bool ?? true
        let savedLead = defaults.object(forKey: Self.meetingReminderLeadKey) as? Int
        meetingReminderLead = savedLead.flatMap { MeetingReminder.leadChoices.contains($0) ? $0 : nil }
            ?? MeetingReminder.defaultLeadMinutes
        let savedRefreshInterval = defaults.integer(forKey: "codex.usage.refreshMinutes")
        codexRefreshMinutes = CodexUsage.refreshIntervals.contains(savedRefreshInterval)
            ? savedRefreshInterval : CodexUsage.defaultRefreshInterval
        let savedHome = defaults.data(forKey: Self.homeLayoutKey).flatMap {
            try? JSONDecoder().decode(HomeLayout.self, from: $0)
        }
        homeLayout = savedHome.map { HomeLayout(cards: $0.cards) } ?? HomeLayout()
        self.defaults = defaults
        settingsLanguage = defaults.string(forKey: "notch.settingsLanguage")
            .flatMap(SettingsLanguage.init(rawValue:)) ?? .traditionalChinese
        let storedContent = defaults.string(forKey: Self.compactContentKey) ?? ""
        let savedMetrics = defaults.stringArray(forKey: Self.compactStatusMetricsKey) ?? []
        var seenMetrics: Set<CompactStatusMetric> = []
        let validMetrics = savedMetrics.compactMap(CompactStatusMetric.init(rawValue:))
            .filter { seenMetrics.insert($0).inserted }
        let defaultMetrics: [CompactStatusMetric] = [.cpu, .memory, .battery, .thermal]
        compactStatusMetrics = validMetrics.isEmpty ? defaultMetrics : validMetrics
        let storedMusic = defaults.string(forKey: Self.compactMusicPreviewKey) ?? ""
        compactMusicPreview = CompactMusicPreview(rawValue: storedMusic) ?? .title
        let storedPlacement = defaults.string(forKey: Self.compactLyricsPlacementKey) ?? ""
        compactLyricsPlacement = CompactLyricsPlacement(rawValue: storedPlacement) ?? .inNotch
        compactContent = CompactContent(rawValue: storedContent) ?? .automatic
        compactStatusWidthOffset = defaults.double(forKey: Self.compactStatusWidthOffsetKey)
        let savedStatusHeight = defaults.object(forKey: Self.compactStatusHeightKey) as? Double ??
            Self.defaultCompactStatusHeight
        statusHeightPreference = CGFloat(savedStatusHeight).clamped(to: Self.compactStatusHeightRange)
        compactDiscEnabled = (defaults.object(forKey: "notch.compactDiscEnabled") as? Bool) ?? true
        compactKeepAwakeEnabled = (defaults.object(forKey: "notch.compactKeepAwakeEnabled") as? Bool) ?? true
        compactShelfEnabled = (defaults.object(forKey: "notch.compactShelfEnabled") as? Bool) ?? true
        compactDevServers = defaults.string(forKey: Self.compactDevServersKey).flatMap(DevServerReminder.init(rawValue:)) ?? .standard
        lyricsEnabled = (defaults.object(forKey: Self.lyricsPreferenceKey) as? Bool) ?? false
        preferredDisplayID = defaults.string(forKey: "notch.preferredDisplayID")
        let savedWidth = defaults.object(forKey: "notch.widthAdjustment") as? Double ?? 0
        widthAdjustment = savedWidth.clamped(to: Self.widthRange)
        let savedThickness = defaults.object(forKey: "notch.thickness") as? Double ?? Self.defaultThickness
        thickness = savedThickness.clamped(to: Self.thicknessRange)
        let savedDelay = defaults.object(forKey: "notch.hoverDelay") as? Double ?? 0.4
        hoverDelay = savedDelay.clamped(to: Self.hoverDelayRange)
        let savedTrigger = defaults.string(forKey: "notch.trigger") ?? ""
        trigger = NotchTrigger(rawValue: savedTrigger) ?? .click
        let savedMotion = defaults.string(forKey: "notch.motion") ?? ""
        motion = NotchMotion(rawValue: savedMotion) ?? .standard
        lyricTransition = LyricTransition(rawValue: defaults.string(forKey: "notch.lyricTransition") ?? "") ?? .rise
        backgroundTheme = defaults.string(forKey: "notch.backgroundTheme")
            .flatMap(NotchBackgroundTheme.init(rawValue:)) ?? .classic
        usageGlowEnabled = defaults.object(forKey: Self.usageGlowKey) as? Bool ?? true
        usageHistoryEnabled = defaults.object(forKey: Self.usageHistoryKey) as? Bool ?? true
        playbackTheme = PlaybackTheme(rawValue: defaults.string(forKey: "notch.playbackTheme") ?? "") ?? .mint
        codexNoticesEnabled = defaults.bool(forKey: "notifications.codex")
        claudeNoticesEnabled = defaults.bool(forKey: "notifications.claude")
        func savedDates(_ prefix: String) -> [NotchNotice.Source: Date] {
            var dates: [NotchNotice.Source: Date] = [:]
            for source in NotchNotice.Source.allCases {
                let seconds = defaults.double(forKey: prefix + source.rawValue)
                if seconds > 0 { dates[source] = Date(timeIntervalSince1970: seconds) }
            }
            return dates
        }
        lastAgentEventDates = savedDates("notifications.lastEvent.")
        hooksWrittenDates = savedDates("notifications.hooksWritten.")
        approvesInNotch = defaults.object(forKey: "notifications.approveInNotch") as? Bool ?? true
        questLog = defaults.data(forKey: "quest.log").flatMap { try? JSONDecoder().decode(QuestLog.self, from: $0) } ?? QuestLog()
        // Earlier versions counted the monsters beaten.
        defaults.removeObject(forKey: "quest.bestiary")
        petEnabled = defaults.object(forKey: "pet.enabled") as? Bool ?? true
        selectedPetID = defaults.string(forKey: "pet.species") ?? ""
        automaticNoticeBanner = defaults.bool(forKey: "notifications.automaticBanner")
        quietInMeetings = defaults.object(forKey: "notifications.quietInMeetings") as? Bool ?? true
        knowsTerminalTabs = defaults.bool(forKey: "notifications.terminalTabs")
        showsAgentActivity = defaults.object(forKey: "notifications.agentActivity") as? Bool ?? true
        compactAgentsEnabled = defaults.object(forKey: "notifications.compactAgents") as? Bool ?? true
        let savedNoticeSize = defaults.object(forKey: "notifications.size") as? Double
        noticeSize = savedNoticeSize.flatMap { value in
            guard value.isFinite else { return nil }
            return CGFloat(value.rounded()).clamped(to: Self.noticeSizeRange)
        } ?? Self.defaultNoticeSize
        noticeStyle = defaults.string(forKey: "notifications.style").flatMap(NoticeStyle.init(rawValue:)) ?? .glass
        sounds = AlertSoundPlayer(defaults: defaults)
        autoHide = defaults.object(forKey: Self.autoHideKey) as? Bool ?? false
        hidesInFullScreen = defaults.object(forKey: Self.hidesInFullScreenKey) as? Bool ?? true
        panelShortcut = defaults.string(forKey: Self.panelShortcutKey).flatMap(PanelShortcut.init(rawValue:)) ?? .off
        avoidsMenuBarIcons = defaults.object(forKey: Self.avoidsMenuBarIconsKey) as? Bool ?? true
        super.init()
        menuBarIcons.onLook = { [weak self] in self?.menuBarIconsLooked() }
        menuBarTuck.onChange = { [weak self] in self?.menuBarIcons.lookSoon() }
        updateOpensBanners()
        // The panel follows the countdown only when it appears or leaves; the views showing the
        // time observe it directly.
        countdown.onActiveChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize() }
        }
        calendarModel.onChange = { [weak self] in self?.updateMeetingReminder() }
        keepAwake.onChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize() }
        }
        shelf.onCountChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize() }
        }
        devServers.onChange = { [weak self] in
            guard let self, self.isExpanded, self.selectedTab == .devServers, !self.isResizingForToggle else { return }
            self.positionPanel(duration: self.tabTransitionDuration, timing: .easeInEaseOut)
        }
        devServers.reminder = compactDevServers
        devServers.onForgottenChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize(peeks: false) }
        }
        countdown.onFinish = { [weak self] in
            self?.sounds.play(.timer)
            self?.showTimerBanner()
        }
        countdown.onAcknowledge = { [weak self] in self?.hideTimerBanner() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = NotchPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.acceptsMouseMovedEvents = true
        // Every theme draws white content on a dark surface; keep system controls such as
        // spinners and context menus dark too when macOS is in Light mode.
        panel.appearance = NSAppearance(named: .darkAqua)
        let hostingView = NotchHostingView(rootView: NotchView(controller: self))
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        panel.contentView = hostingView
        self.panel = panel
        lyrics.didChange = { [weak self] in self?.trackChanged() }
        updateDisplayOptions()
        positionPanel()
        panel.orderFrontRegardless()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(receiveCodexEvent(_:)), name: NotchNotice.agentEvent, object: nil
        )
        startApprovalServer(ApprovalServer())
        // The collapsed fight tells thinking from working only when it knows the hooks report steps.
        refreshHookStates()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(receiveClaudeUsage(_:)), name: ClaudeUsage.updated, object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(receiveClaudeContext(_:)), name: ClaudeUsage.contextReported, object: nil
        )
        for name in [Self.screenLocked, Self.screenUnlocked] {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(workspaceVisibilityChanged(_:)), name: name, object: nil
            )
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(workspaceVisibilityChanged(_:)), name: name, object: nil)
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(activeSpaceChanged(_:)), name: name, object: nil)
        }
        reloadClaudeUsage()
        // The reminder reads events only with access already granted; it never asks for it.
        if meetingReminderEnabled && CalendarModel.currentAccess() == .granted { calendarModel.activate() }
        hotKeys = GlobalHotKeys()
        registerPanelShortcut()
        startWatchingFileDrags()
        statusMenu = StatusMenu(controller: self)
        menuBarTuck.start(on: MenuBarTuckItems.bar(
            language: { [weak self] in self?.settingsLanguage ?? .traditionalChinese },
            cover: { [weak self] in self.flatMap { $0.isExpanded ? nil : $0.panel?.frame } },
            click: { [weak self] in self?.menuBarTuck.click() }))
        updatePanelObservation()
        updateFullScreenState()
        updateRevealMonitors()
        updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        if setup.showsOnboarding {
            settingsCategory = .general
            showSettings()
        }
        Task { [weak self] in
            await self?.warmUpPages()
        }
    }

    /// Lays the slowest pages out once out of sight. The first layout of a page in a process also
    /// resolves its view types, which would otherwise hold up the first click that opens it.
    /// Nothing here may read or ask for anything as it appears.
    private func warmUpPages() async {
        // Long enough after launch for the collapsed bar to be up.
        try? await Task.sleep(for: .seconds(1))
        layOutUnseen(NotchHomeView(controller: self, status: systemStatus))
        // Apart, so none of them adds to a click that comes in between.
        try? await Task.sleep(for: Self.warmUpGap)
        layOutUnseen(NotchStatusView(status: systemStatus, fanControl: fanControl, language: settingsLanguage))
        try? await Task.sleep(for: Self.warmUpGap)
        layOutUnseen(NotchQuestView(controller: self))
        try? await Task.sleep(for: Self.warmUpGap)
        // Only its rows: the page itself starts reading usage as it appears.
        layOutUnseen(NotchAIUsageView(controller: self).rows)
    }

    private static let warmUpGap: Duration = .milliseconds(300)

    private func layOutUnseen(_ page: some View) {
        guard !isExpanded else { return }
        let view = NSHostingView(rootView: page)
        view.frame = CGRect(x: 0, y: 0, width: 488, height: 320)
        view.layoutSubtreeIfNeeded()
    }

    /// A track came, went, started or stopped, which can change what the collapsed bar shows.
    func trackChanged() {
        let track = lyrics.track
        let hadTrack = hasCompactTrack
        let previousPreview = resolvedCompactContent
        let showedDisc = showsCompactDisc
        hasCompactTrack = track != nil
        isCompactTrackPlaying = track.map { $0.playing != false } ?? false
        let previewChanged = resolvedCompactContent != previousPreview
        let discChanged = showsCompactDisc != showedDisc
        if previewChanged && !isExpanded {
            hoverTask?.cancel()
            hoverTask = nil
            supplementalStatusClosingUntil = nil
            updatePanelObservation()
        }
        let lyricsVisibilityChanged = showsLyricsBelowNotch != (belowNotchLyricsPanel?.isVisible ?? false)
        if !isResizingForToggle &&
            (lyricsVisibilityChanged ||
             (!isExpanded && (previewChanged || discChanged || hadTrack != hasCompactTrack)) ||
             (isExpanded && selectedTab == .music && hadTrack != hasCompactTrack)) {
            positionPanel()
        }
        objectWillChange.send()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        updateDisplayOptions()
        menuBarIcons.startOver()
        positionPanel()
        panel?.orderFrontRegardless()
        updateFullScreenState()
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        // Waiting hooks hand their requests back to the agents' own windows.
        approvalServer?.stop()
        fanControl.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        fileDragMonitors.forEach(NSEvent.removeMonitor)
        agentSessionExpiry?.cancel()
        quotaResetTask?.cancel()
        meetingReminderTask?.cancel()
        meetingBannerTask?.cancel()
        timerBannerTask?.cancel()
        noticeTimeout?.cancel()
        noticeLifetimeTask?.cancel()
        cancelNoticeExit()
        toggleTransition?.cancel()
        hoverTask?.cancel()
        tuckTask?.cancel()
        fullScreenCheck?.cancel()
        hotKeys?.unregisterAll()
        dismissalMonitors.forEach(NSEvent.removeMonitor)
        revealMonitors.forEach(NSEvent.removeMonitor)
        systemStatus.setActive(false)
        menuBarIcons.setActive(false)
        menuBarTuck.stop()
        lyrics.stop()
    }

    private var visibleHomeCards: [HomeLayout.Card] {
        isExpanded && selectedTab == .home ? homeLayout.cards : []
    }

    /// The cards Home can still add; a Mac without fans is not offered theirs.
    var availableHomeKinds: [HomeLayout.Kind] {
        homeLayout.availableKinds.filter { $0 != .fans || fanControl.hasFans }
    }

    private var visibleGalleryKinds: [HomeLayout.Kind] {
        guard isExpanded, selectedTab == .home, isEditingHome, isShowingCardGallery else { return [] }
        return availableHomeKinds
    }

    private var observesPlayback: Bool {
        lyricsEnabled || (isExpanded && selectedTab == .music) ||
            visibleHomeCards.contains { $0.kind == .music } || visibleGalleryKinds.contains(.music) ||
            (!isExpanded && observesCompactMusic)
    }

    /// The displays are off, the screen is locked, or another user has the session, so nothing on
    /// screen can show a reading.
    @Published private var areScreensAsleep = false
    @Published private var isScreenLocked = false
    @Published private var isSessionInactive = false
    var canReadPanel: Bool { !areScreensAsleep && !isScreenLocked && !isSessionInactive }
    /// The panel can be read and is not tucked above the screen. Readings and animations stop otherwise.
    var isPanelInSight: Bool { canReadPanel && !isTucked }

    /// Posted by the system when the screen locks and unlocks, which neither sleeps the displays
    /// nor resigns the session.
    static let screenLocked = Notification.Name("com.apple.screenIsLocked")
    static let screenUnlocked = Notification.Name("com.apple.screenIsUnlocked")

    @objc func workspaceVisibilityChanged(_ notification: Notification) {
        let couldRead = canReadPanel
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: areScreensAsleep = true
        case NSWorkspace.screensDidWakeNotification: areScreensAsleep = false
        case Self.screenLocked: isScreenLocked = true
        case Self.screenUnlocked: isScreenLocked = false
        case NSWorkspace.sessionDidResignActiveNotification: isSessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: isSessionInactive = false
        default: return
        }
        if canReadPanel != couldRead { updatePanelObservation() }
        if canReadPanel { updateMeetingReminder() }
    }

    private func updatePanelObservation() {
        let statusIsVisible = isExpanded && selectedTab == .status
        let homeCards = visibleHomeCards
        let homeKinds = homeCards.map(\.kind) + visibleGalleryKinds
        let displaysStatus = statusIsVisible || homeKinds.contains(where: \.isSystem) ||
            (!isExpanded && showsStatusSummary && displayedCompactMetrics.contains(where: \.isSystem))
        let compactShowsDetails = !isExpanded && showsStatusSummary &&
            (displayedCompactMetrics.contains(.disk) || displayedCompactMetrics.contains(.network))
        let homeShowsDetails = homeKinds.contains(.disk) || homeKinds.contains(.network)
        // Sampling stops while no one can see the panel, which saves power.
        systemStatus.setActive(displaysStatus && isPanelInSight,
                               includesStorageAndNetwork: statusIsVisible || compactShowsDetails || homeShowsDetails,
                               showsTrends: statusIsVisible || homeCards.contains { card in
                                   card.width >= 3 && [.cpu, .memory, .network].contains(card.kind)
                               }, includesFans: statusIsVisible || homeKinds.contains(.fans),
                               includesTemperature: statusIsVisible || homeKinds.contains(.thermal) ||
                                   (!isExpanded && showsStatusSummary && displayedCompactMetrics.contains(.thermal)))
        menuBarIcons.setActive(avoidsMenuBarIcons && !isExpanded && isPanelInSight)
        mirror.setActive(isExpanded && selectedTab == .mirror && canReadPanel)
        let showsDevServers = isExpanded ? selectedTab == .devServers && canReadPanel : compactDevServers != .off && isPanelInSight
        devServers.show(to: showsDevServers ? (isExpanded ? .page : .circle) : nil)
        lyrics.setLyricsEnabled(lyricsEnabled)
        if observesPlayback {
            if lyrics.connection == .off { lyrics.start() }
        } else if lyrics.connection != .off {
            lyrics.stop()
        }
    }

    func reconnectPlayback() {
        guard observesPlayback else { return }
        lyrics.stop()
        lyrics.start()
    }

    func showMusicSettings() {
        settingsCategory = .music
        showSettings()
    }

    func toggle() {
        hoverTask?.cancel()
        forgetFileDrag()
        setExpanded(!isExpanded)
    }

    func togglePinnedApp(_ app: NotchTab) {
        guard NotchTab.apps.contains(app) else { return }
        let shouldPin = !pinnedApps.contains(app)
        pinnedApps = NotchTab.apps.filter { $0 == app ? shouldPin : pinnedApps.contains($0) }
        defaults.set(pinnedApps.map(\.rawValue), forKey: Self.pinnedAppsKey)
    }

    private func updatePanelSize(peeks: Bool = true) {
        hoverTask?.cancel()
        showsSupplementalStatus = false
        supplementalStatusClosingUntil = nil
        positionPanel()
        if peeks { peek() }
    }

    private func setExpanded(_ expanded: Bool) {
        toggleTransition?.cancel()
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0
            : motion.duration(expanding: expanded)
        isResizingForToggle = duration > 0
        isExpanded = expanded
        updateOpensBanners()
        if !expanded {
            showsAllAgents = false
            showsQuestLog = false
        }
        if expanded, selectedTab == .agents { refreshHookStates() }
        showsSupplementalStatus = false
        supplementalStatusClosingUntil = nil
        if expanded {
            cancelNoticeExit()
            tuckTask?.cancel()
            tuckTask = nil
            isTucked = false
        }
        if !expanded {
            isEditingHome = false
            // The panel is already collapsing, so the page switch does not resize it.
            if selectedTab == .mirror { selectedTab = tabBeforeMirror }
            releasePanelKeys()
            forgetFileDrag()
        }
        updatePanelObservation()
        if expanded {
            startMonitoringDismissal()
        } else {
            dismissalMonitors.forEach(NSEvent.removeMonitor)
            dismissalMonitors.removeAll()
        }
        positionPanel(duration: duration)
        if !expanded { updateAutoHide(pointer: NSEvent.mouseLocation) }
        scheduleNoticeTimeout()
        guard duration > 0 else { return }
        toggleTransition = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.12)) { self.isResizingForToggle = false }
            self.positionPanel()
            self.scheduleNoticeTimeout()
        }
    }

    private func startMonitoringDismissal() {
        guard dismissalMonitors.isEmpty else { return }
        let mouseDown: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // AppKit delivers these monitor callbacks on the main thread.
        let local = NSEvent.addLocalMonitorForEvents(matching: [mouseDown, .keyDown]) { [weak self] event in
            guard let self, self.isExpanded else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }
                self.handleEscape()
                return nil
            }
            if let window = event.window, window === self.panel || window === self.settingsWindow {
                return event
            }
            self.setExpanded(false)
            return event
        }
        let outsideClick = NSEvent.addGlobalMonitorForEvents(matching: mouseDown) { [weak self] _ in
            guard let self, self.isExpanded else { return }
            self.setExpanded(false)
        }
        let globalEscape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, self.isExpanded else { return }
            self.handleEscape()
        }
        dismissalMonitors = [local, outsideClick, globalEscape].compactMap { $0 }
    }

    /// Escape steps back one level: it leaves Home editing first, then collapses the panel.
    private func handleEscape() {
        if isEditingHome {
            isEditingHome = false
        } else {
            setExpanded(false)
        }
    }

    func showSettings() {
        if settingsCategory.map(SettingsCategory.reports.contains) == true { settingsCategory = .general }
        showWindow()
    }

    func showReport(_ report: SettingsCategory = .overview) {
        settingsCategory = report
        showWindow()
    }

    private func showWindow() {
        hoverTask?.cancel()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 880, height: 640),
                styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Boughmate"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 680, height: 440)
            window.center()
            // The checks have no bundle, and would leave a preferences file of their own behind.
            if Bundle.main.bundleIdentifier != nil { window.setFrameAutosaveName("Boughmate.window") }
            // While settings is active, pointer movement reaches the app only through its key window.
            window.acceptsMouseMovedEvents = true
            NotificationCenter.default.addObserver(self, selector: #selector(settingsWillClose(_:)),
                                                   name: NSWindow.willCloseNotification, object: window)
            settingsWindow = window
        }
        if let window = settingsWindow, !(window.contentView is NSHostingView<NotchSettingsView>) {
            let content = NSHostingView(rootView: NotchSettingsView(controller: self))
            content.sizingOptions = []
            window.contentView = content
        }
        // With its window open Boughmate is an ordinary app, in the Dock and the app switcher.
        NSApp.mainMenu = AppMenu.make(for: self)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// A closed window keeps its views running, such as the pet previews, so Settings drops them
    /// and draws them again when it opens. The window itself stays, with its size and place.
    @objc private func settingsWillClose(_ notification: Notification) {
        settingsWindow?.contentView = NSView()
        NSApp.setActivationPolicy(.accessory)
    }

    /// A click on the Dock icon brings back a minimised or covered window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow?.deminiaturize(nil)
        showWindow()
        return false
    }

    private var keepsRevealed: Bool {
        isExpanded || notices.visible != nil || meetingBanner != nil || timerBannerIsDue || (!autoHide && !tucksForFullScreen)
    }

    /// Briefly shows a tucked notch so size adjustments are visible on the real panel.
    private func peek() {
        guard autoHide || tucksForFullScreen, !isExpanded else { return }
        tuckTask?.cancel()
        tuckTask = nil
        setTucked(false)
        scheduleTuck(after: Self.peekDuration)
    }

    private func scheduleTuck(after delay: TimeInterval) {
        guard tuckTask == nil else { return }
        tuckTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.tuckTask = nil
            self.updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        }
    }

    /// Reveals the tucked notch when the pointer touches its hot zone, and tucks it after the pointer leaves.
    func updateAutoHide(pointer: NSPoint, immediate: Bool = false) {
        let revealed = !isTucked
        let wantsReveal = keepsRevealed ||
            (revealed ? revealedFrame.insetBy(dx: -12, dy: -12).contains(pointer) : revealHotZone.contains(pointer))
        if wantsReveal {
            tuckTask?.cancel()
            tuckTask = nil
            setTucked(false)
        } else if revealed {
            if immediate {
                tuckTask?.cancel()
                tuckTask = nil
                setTucked(true)
            } else {
                scheduleTuck(after: Self.tuckDelay)
            }
        }
    }

    private func setTucked(_ tucked: Bool) {
        guard isTucked != tucked else { return }
        if tucked {
            hoverTask?.cancel()
            showsSupplementalStatus = false
            supplementalStatusClosingUntil = nil
        }
        isTucked = tucked
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0
            : motion.duration(expanding: !tucked)
        // It slides in at the size that the menu bar icons leave it now.
        if !tucked { updatePanelObservation() }
        positionPanel(duration: duration, timing: tucked ? .easeIn : .easeOut)
        if tucked {
            // The readings stay on the bar until it has slid out of sight.
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in self?.updatePanelObservation() }
        }
    }

    private func updateRevealMonitors() {
        revealMonitors.forEach(NSEvent.removeMonitor)
        revealMonitors.removeAll()
        guard autoHide || tucksForFullScreen, panel != nil else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        // AppKit delivers these monitor callbacks on the main thread.
        let global = NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in
            self?.updateAutoHide(pointer: NSEvent.mouseLocation)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in
            self?.updateAutoHide(pointer: NSEvent.mouseLocation)
            return event
        }
        revealMonitors = [global, local].compactMap { $0 }
    }

    func hoverChanged(_ isInside: Bool) {
        hoverTask?.cancel()
        hoverTask = nil
        updateAutoHide(pointer: NSEvent.mouseLocation)
        if !isInside, tabBeforeFileDrag != nil, fileDragTask == nil, !isFileDragOver {
            closeAfterFileDrag(in: Self.fileDragExitDelay)
        }
        guard isInside else {
            if showsSupplementalStatus { setSupplementalStatus(false) }
            return
        }
        // When a click opens the panel, hovering over Status shows the supplemental row.
        let showsSupplemental = canShowSupplementalStatus
        guard !isExpanded, !isResizingForToggle, showsSupplemental || trigger == .hover else { return }
        if showsSupplemental, let closingUntil = supplementalStatusClosingUntil,
           ContinuousClock.now < closingUntil {
            setSupplementalStatus(true)
            return
        }
        let delay = showsSupplemental ? 0.2 : hoverDelay
        hoverTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.hoverTask = nil
            if showsSupplemental {
                guard self.canShowSupplementalStatus else { return }
                self.setSupplementalStatus(true)
            } else {
                self.setExpanded(true)
            }
        }
    }

    private func setSupplementalStatus(_ visible: Bool) {
        guard showsSupplementalStatus != visible else { return }
        let duration = supplementalStatusMotion
        showsSupplementalStatus = visible
        supplementalStatusClosingUntil = visible ? nil : ContinuousClock.now + .seconds(duration)
        positionPanel(duration: duration, timing: .easeOut)
    }

    private static let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")

    /// The screen the panel is on.
    private var currentScreen: NSScreen? {
        guard let displayID else { return nil }
        return NSScreen.screens.first { $0.deviceDescription[Self.screenNumber] as? NSNumber == displayID }
    }

    private func updateDisplayOptions() {
        let screens = NSScreen.screens
        let nameCounts = Dictionary(grouping: screens, by: \.localizedName)
        displayOptionsByNumber.removeAll(keepingCapacity: true)
        let options: [DisplayOption] = screens.enumerated().compactMap { index, screen in
            guard let number = screen.deviceDescription[Self.screenNumber] as? NSNumber,
                  let id = FullScreenDetector.persistentID(for: number) else { return nil }
            let name = screen.localizedName
            let title = nameCounts[name, default: []].count > 1
                ? settingsLanguage.format("%@（螢幕 %@）", name, "\(index + 1)") : name
            let option = DisplayOption(id: id, name: title)
            displayOptionsByNumber[number] = option
            return option
        }
        displayOptions = options
        if let displayID, let name = displayOptionsByNumber[displayID]?.name, activeDisplayName != name {
            activeDisplayName = name
        }
    }

    private func positionPanel(duration: TimeInterval = 0,
                               timing: CAMediaTimingFunctionName = .easeOut) {
        let screens = NSScreen.screens
        let preferredScreen = preferredDisplayID.flatMap { id in
            screens.first { screen in
                guard let number = screen.deviceDescription[Self.screenNumber] as? NSNumber else { return false }
                return displayOptionsByNumber[number]?.id == id
            }
        }
        guard let panel, let screen = preferredScreen ?? currentScreen ??
            screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? screens.first else { return }
        let screenNumber = screen.deviceDescription[Self.screenNumber] as? NSNumber
        displayID = screenNumber
        let displayName = screenNumber.flatMap { displayOptionsByNumber[$0]?.name }
            ?? screen.localizedName
        if activeDisplayName != displayName { activeDisplayName = displayName }
        let topInset = screen.safeAreaInsets.top
        if cameraInset != topInset { cameraInset = topInset }
        var centerX = screen.frame.midX
        var automaticWidth: CGFloat = 148
        var minimumWidth: CGFloat = 0
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX {
            centerX = (left.maxX + right.minX) / 2
            minimumWidth = right.minX - left.maxX
            automaticWidth = minimumWidth + 20
        }
        let availableWidth = 2 * min(centerX - screen.frame.minX, screen.frame.maxX - centerX)
        if cameraWidth != minimumWidth { cameraWidth = minimumWidth }
        if availablePanelWidth != availableWidth { availablePanelWidth = availableWidth }
        if !canShowSupplementalStatus, showsSupplementalStatus {
            showsSupplementalStatus = false
            supplementalStatusClosingUntil = nil
        }
        let preferredWidth = max(minimumWidth, automaticWidth + widthAdjustment)
        let availableMainWidth = max(minimumWidth, availableWidth - 2 * compactDiscSpace)
        let fullWidth = showsCompactBattle ? compactBattleWidth : showsStatusSummary ? compactStatusWidth :
            min(availableMainWidth, showsCompactMusicText ? configuredMusicPreviewWidth : preferredWidth)
        if fullCollapsedWidth != fullWidth { fullCollapsedWidth = fullWidth }
        let pageWidth: CGFloat
        let pageHeight: CGFloat
        switch selectedTab {
        case .home:
            pageWidth = 488
            pageHeight = NotchHomeView.contentHeight(homeLayout, editing: isEditingHome,
                                                     gallery: isShowingCardGallery && !availableHomeKinds.isEmpty)
        case .appManager:
            pageWidth = NotchView.appManagerWidth
            pageHeight = NotchView.appManagerHeight
        case .timer:
            pageWidth = 440
            pageHeight = NotchTimerView.contentHeight
        case .calendar:
            pageWidth = 488
            pageHeight = NotchCalendarView.contentHeight
        case .keepAwake:
            pageWidth = 440
            pageHeight = NotchKeepAwakeView.contentHeight
        case .shelf:
            pageWidth = NotchShelfView.width
            pageHeight = NotchShelfView.contentHeight
        case .mirror:
            pageWidth = NotchMirrorView.width
            pageHeight = NotchMirrorView.contentHeight
        case .devServers:
            pageWidth = NotchDevServersView.width
            pageHeight = NotchDevServersView.contentHeight(devServers.servers,
                                                           width: min(availableWidth, max(pageWidth, preferredWidth + 72)))
        case .aiUsage:
            pageWidth = 488
            pageHeight = currentAIUsagePageHeight
            aiUsagePageHeight = pageHeight
        case .agents:
            pageWidth = NotchQuestView.width
            let openWidth = min(availableWidth, max(pageWidth, preferredWidth + 72))
            if agentsPageWidth != openWidth { agentsPageWidth = openWidth }
            pageHeight = NotchQuestView.contentHeight(self)
            agentsPageHeight = pageHeight
        case .status:
            pageWidth = 520
            pageHeight = NotchStatusView.contentHeight(showsFans: fanControl.hasFans)
        case .music:
            pageWidth = 440
            pageHeight = lyrics.track == nil
                ? NotchView.idleMusicHeight
                : NotchView.playbackHeight(showsLyrics: lyricsEnabled)
        }
        let expandedWidth = min(availableWidth, max(pageWidth, preferredWidth + 72))
        let expandedHeight = topInset + NotchView.headerHeight + pageHeight
        let contentHeight = showsCompactLeading && minimumWidth == 0 ? compactDiscDiameter : 0
        let compactHeight: CGFloat
        if usesStatusRow {
            compactHeight = compactStatusBaseHeight + (showsSupplementalStatus ? compactStatusRevealHeight : 0)
        } else if showsCompactMusicText {
            compactHeight = CompactMusicLayout(cameraInset: topInset, besideCamera: showsCompactMusicBesideCamera)
                .height(thickness)
        } else if topInset > 0, resolvedCompactContent == .music {
            // The thickness makes room for the title. With nothing to play the bar is only the notch.
            compactHeight = topInset
        } else {
            compactHeight = topInset + max(thickness, contentHeight)
        }
        // A meeting about to start takes the banner over an agent's notice, which waits beside the
        // bar or on the pet until the meeting's banner goes.
        // While the panel is collapsed and no meeting has the banner, a request the notch can answer
        // shows its card whatever the banner setting. Expanded, only a notice the person opens
        // gets a banner, below the panel.
        let showsApprovalCard = visiblePendingApproval != nil && (isExpanded ? notices.isReviewing : meetingBanner == nil)
        if !showsApprovalCard {
            approvalCardShown = nil
        } else if let pending = visiblePendingApproval {
            // A row that comes or goes above the card moves it under a pointer that stays.
            let top = isExpanded ? expandedHeight : compactHeight
            if approvalCardShown?.face != pending.face || approvalCardTop != top { approvalCardShown = (pending.face, .now) }
            approvalCardTop = top
        }
        let showsBanner = notices.isReviewing || closingNotice != nil ||
            (!isExpanded && (meetingBanner != nil || showsTimerBanner || showsApprovalCard)) ||
            notices.hasOwnBanner
        let bannerSpace = showsBanner
            ? (showsApprovalCard ? approvalCardHeight : noticeBannerHeight) + Self.noticeBannerGap : 0
        let bannerWidth = min(showsApprovalCard ? approvalCardWidth : noticeBannerWidth, availableMainWidth)
        // Whole points keep the widened panel symmetric, so its centre never drifts by half a point.
        func inset(around width: CGFloat) -> CGFloat {
            showsBanner ? max(0, ((bannerWidth - width) / 2).rounded(.up)) : 0
        }
        // The pet stays inside the collapsed bar's row instead of hanging below it, keeping a
        // recognisable minimum on the thinnest bars. Expanded, it grows to half the panel's body.
        let rowSize = (usesStatusRow ? compactStatusBaseHeight : compactHeight).clamped(to: Self.petSizeRange)
        let hasPet = petEnabled && selectedPet != nil
        let noticeRowHeight = isExpanded ? expandedNoticeRowHeight : (usesStatusRow ? compactStatusBaseHeight : compactHeight)
        let noticeTarget = showsBanner || notices.current == nil || hasPet
            ? 0 : min(noticeRowHeight, noticeSize) + 14 + Self.noticeGap
        // What stands on the right is pushed out by a banner wider than the bar.
        let beside = hasPet ? rowSize + Self.noticeGap : noticeTarget
        let display = FullScreenDetector.bounds(of: screen), edge = centerX + minimumWidth / 2
        let firstIcon = avoidsMenuBarIcons ? menuBarIcons.firstIcon(on: display, rightOf: edge) : nil
        barSpot = (display, edge, firstIcon)
        let fit = BarFit(room: firstIcon.map { $0 - Self.menuBarIconGap - centerX }, width: fullWidth,
                         minimum: minimumCollapsedWidth, beside: beside > 0 ? beside + inset(around: fullWidth) : 0)
        if collapsedWidth != fit.width { collapsedWidth = fit.width }
        let side = isExpanded ? .right : fit.side
        if companionSide != side { companionSide = side }
        let mainWidth = isExpanded ? expandedWidth : fit.width
        let bannerInset = inset(around: mainWidth)
        if noticeBannerSpace != bannerSpace { noticeBannerSpace = bannerSpace }
        if noticeBannerInset != bannerInset { noticeBannerInset = bannerInset }
        let sideSpace = max(0, (availableWidth - mainWidth) / 2 - bannerInset - (side == .left ? compactDiscSpace : 0))
        let availablePetHeight = isExpanded ? max(0, expandedHeight - topInset - 8) : rowSize
        let expandedPetSize = min(Self.expandedPetMaximum, ((expandedHeight - topInset) / 2).rounded(.down))
        let petTarget = isExpanded ? max(rowSize, expandedPetSize) : rowSize
        let diameter = hasPet
            ? min(petTarget, availablePetHeight, max(0, sideSpace - Self.noticeGap)) : 0
        let petSpace = diameter > 0 ? diameter + Self.noticeGap : 0
        let compactBodyHeight = compactHeight + bannerSpace
        let bottomSpace = isExpanded ? 0 : max(0, diameter - compactBodyHeight)
        if petWidth != petSpace { petWidth = petSpace }
        if petDiameter != diameter { petDiameter = diameter }
        if petBottomSpace != bottomSpace { petBottomSpace = bottomSpace }
        let noticeSpace = min(noticeTarget, sideSpace)
        if noticeWidth != noticeSpace { noticeWidth = noticeSpace }
        let target = CGSize(width: mainWidth + compactDiscSpace + noticeSpace + petSpace + bannerInset * 2,
                            height: isExpanded ? expandedHeight + bannerSpace : compactBodyHeight + bottomSpace)
        let top = screen.frame.maxY
        var targetFrame = NSRect(x: centerX - mainWidth / 2 - leadingSpace - bannerInset, y: top - target.height,
                                 width: target.width, height: target.height)
        let tucked = isTucked && !isExpanded
        if !isExpanded {
            revealedFrame = targetFrame
            // A built-in display reveals from the camera housing; an external one from a thin top strip.
            let hotWidth = minimumWidth > 0 ? minimumWidth : collapsedWidth
            let hotHeight = max(topInset, 3)
            // The pointer pinned to the top edge reports y == top, so the zone extends one point past it.
            revealHotZone = NSRect(x: centerX - hotWidth / 2, y: top - hotHeight, width: hotWidth, height: hotHeight + 1)
        }
        if tucked {
            // Slide the unchanged panel above the top edge: a pure translation needs no per-frame relayout.
            targetFrame.origin.y = top
        }
        if shapeSize != targetFrame.size { shapeSize = targetFrame.size }
        let caption = prepareLyricsPanel(below: targetFrame.minY + bottomSpace, centerX: centerX,
                                         mainWidth: mainWidth, availableWidth: availableWidth, level: panel.level)
        let bar = NSRect(x: centerX - mainWidth / 2, y: targetFrame.maxY - compactHeight, width: mainWidth, height: compactHeight)
        let glow = prepareUsageGlow(around: bar, below: panel)
        // Use the same animator for immediate updates so they supersede any in-flight resize.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            panel.animator().setFrame(targetFrame, display: true)
            panel.animator().alphaValue = tucked ? 0 : 1
            if let glow {
                // Expanded, the panel shows the readings itself; the glow waits around the collapsed bar.
                if !isExpanded { glow.panel.animator().setFrame(glow.frame, display: true) }
                glow.panel.animator().alphaValue = tucked || isExpanded ? 0 : 1
            }
            if let caption {
                caption.panel.animator().setFrame(caption.frame, display: true)
            }
        }
    }

    private func prepareLyricsPanel(below top: CGFloat, centerX: CGFloat, mainWidth: CGFloat,
                                    availableWidth: CGFloat, level: NSWindow.Level) -> (panel: NSPanel, frame: NSRect)? {
        guard showsLyricsBelowNotch else {
            if let caption = belowNotchLyricsPanel, caption.isVisible { caption.orderOut(nil) }
            return nil
        }
        let width = min(availableWidth, max(360, mainWidth))
        let height: CGFloat = 36
        let frame = NSRect(x: centerX - width / 2, y: top - height, width: width, height: height)
        let caption: NSPanel
        if let existing = belowNotchLyricsPanel {
            caption = existing
        } else {
            caption = makeClickThroughPanel(frame: frame, level: level, content: BelowNotchLyricsView(controller: self))
            belowNotchLyricsPanel = caption
        }
        if !caption.isVisible {
            caption.setFrame(frame, display: true)
            caption.orderFrontRegardless()
        }
        return (caption, frame)
    }

    /// A clear window beside the panel that only shows something; clicks go to what is under it.
    private func makeClickThroughPanel(frame: NSRect, level: NSWindow.Level, content: some View) -> NSPanel {
        // Unconstrained like the panel, so one that follows it can slide above the top edge.
        let window = NotchPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.hidesOnDeactivate = false
        window.level = level
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []
        window.contentView = hosting
        return window
    }
}

/// How thick the collapsed bar is with a title or lyrics in it.
struct CompactMusicLayout {
    let cameraInset: CGFloat
    let besideCamera: Bool

    /// The text needs its own height, and beside the camera the bar also covers the camera.
    var minimumThickness: CGFloat {
        besideCamera ? max(cameraInset, NotchController.compactTextHeight) : NotchController.compactTextHeight
    }

    func drawnThickness(_ thickness: CGFloat) -> CGFloat { max(thickness, minimumThickness) }

    /// Text that does not fit beside the camera hangs below it.
    func height(_ thickness: CGFloat) -> CGFloat {
        (besideCamera ? 0 : cameraInset) + drawnThickness(thickness)
    }
}

final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
