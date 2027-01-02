import Foundation

/// A Claude Code or Codex session that has started a turn and not finished it, as its hooks
/// last reported. Only hook events change it, so nothing is sampled in the background.
struct AgentSession: Equatable, Identifiable {
    enum State: Equatable {
        case working
        /// Waiting for someone. This holds until the notch answers, the call that asked has its
        /// result, or the session's next turn event.
        case askedForApproval
    }

    struct Departure: Equatable {
        let from: QuestSpot
        let at: Date
    }

    /// "source:session", the same key a notice's `sessionID` uses.
    let id: String
    let source: NotchNotice.Source
    var project: String?
    /// The pet that stands for the project on the quest page.
    var animal = QuestAnimal.all[0]
    /// The project's level, or nil when the session names no project.
    var level: Int?
    /// The turn that just ended raised the level.
    var leveledUp = false
    /// "Lv.3", or that it has just reached it.
    func levelText(in language: SettingsLanguage) -> String? {
        level.map { leveledUp ? language.text("升級了") + " Lv.\($0)" : "Lv.\($0)" }
    }
    /// Who took the last step: a subagent's ID, or nil for the agent itself.
    private(set) var lastMover: String?
    /// The app the agent runs in, so a click can bring it forward.
    var appID: String?
    /// The terminal it runs in there, so the click goes to its tab.
    var tty: String?
    var state: State
    /// When the turn started; a session without an end event is dropped a while after this.
    let started: Date
    /// When the last event arrived.
    var lastEvent: Date
    /// The start it stands in line by, if it was called back from a celebration: that of its earlier turn.
    var inLineSince: Date?
    /// Where it last set out from, and when. Nil when it was in the field already.
    var departure: Departure?
    /// How often it was wanted in its place before it had walked there, to ask or to celebrate. Each time it
    /// fades in there, as another view, instead of jumping.
    var shortcuts = 0
    /// It was in the field when this turn began, so it thinks there instead of by the fire.
    var beganInField = false
    /// What the agent itself is doing, until its next tool.
    var activity: AgentActivity?
    /// The subagents at work, in the order they were sent out.
    var helpers: [AgentHelper] = [] {
        didSet { if !helpers.isEmpty { facesBoss = true } }
    }
    /// The turn sent out a subagent. It holds after the last one is back, which is before the turn ends.
    private(set) var facesBoss = false
    /// The agent finished its turn while subagents it sent out still work in the background.
    var isAwaitingHelpers = false
    /// What the hooks call the turn, or nil if they did not say.
    private(set) var turn: String?
    private(set) var formerTurn: String?
    /// The agent has replied, with subagents still out. They wake it with a prompt that has a new name for the turn.
    private(set) var hasReplied = false
    /// Nothing is known of the agent itself: a subagent asked after its turn had ended.
    var isOnlyHelpers = false
    /// Whoever was left has come back.
    var isOver: Bool { isOnlyHelpers && helpers.isEmpty }
    /// Who asked for approval, by subagent ID ("" for the agent itself), and the calls each asked
    /// about. One asker can wait on several calls it made side by side.
    private(set) var askers: [String: [String]] = [:]
    /// How long the turn has worked and waited. It follows `askers`, except that a later step from whoever
    /// asked ends the wait here, while the hand stays up until the request is known to be answered.
    var meter = TurnMeter()

    static let helperLimit = 32

    /// A new request usually means the asker's earlier ones were answered: one declined in Codex's own
    /// window sends no result. `besideOpen` says an earlier one still waits, so these came side by side.
    mutating func ask(helper: String?, call: String?, besideOpen: Bool = false, at now: TurnMeter.Instant = .now) {
        // It may have been sent out before anything was known of the session.
        if let helper { apply(.helperStarted(id: helper, name: nil), at: now) }
        state = .askedForApproval
        if !besideOpen { askers[helper ?? ""] = nil }
        askers[helper ?? "", default: []].append(call ?? "")
        meter.ask(helper ?? "", call ?? "", at: now)
    }

    /// Someone answered this one; others may still wait, even one that asks for the same call.
    mutating func answer(asker: String, call: String, at now: TurnMeter.Instant = .now) {
        if let index = askers[asker]?.firstIndex(of: call) { askers[asker]?.remove(at: index) }
        if askers[asker]?.isEmpty == true { askers[asker] = nil }
        meter.keep(askers, at: now)
        if askers.isEmpty { state = .working }
    }

    func isWaiting(asker: String, call: String) -> Bool { askers[asker]?.contains(call) == true }

    mutating func settleApprovals() {
        state = .working
        askers = [:]
    }

    /// Takes in a step. A tool about to run does not answer an approval: it may come from another
    /// call or subagent running beside the one that asked. A result for the call that asked does.
    mutating func apply(_ step: AgentReport.Step, at now: TurnMeter.Instant = .now) {
        switch step {
        case .using(let activity, nil):
            self.activity = named(activity)
            lastMover = nil
            isOnlyHelpers = false
            // A finished subagent wakes its agent, which goes on without a new prompt.
            isAwaitingHelpers = false
        case .using(let activity, let helper?):
            guard let index = helpers.firstIndex(where: { $0.id == helper }) else { return }
            helpers[index].activity = named(activity)
            lastMover = helper
        case .helperStarted(let id, let name):
            guard helpers.count < Self.helperLimit, !helpers.contains(where: { $0.id == id }) else { return }
            helpers.append(AgentHelper(id: id, name: name))
        case .helperStopped(let id):
            helpers.removeAll { $0.id == id }
            if lastMover == id { lastMover = nil }
            withdraw(at: now) { asker, _ in asker == id }
            // The agent wakes to read the last result, and its next Stop ends the session.
            if helpers.isEmpty { isAwaitingHelpers = false }
        case .resolved(let helper, nil):
            withdraw(at: now) { asker, _ in asker == helper ?? "" }
        case .resolved(_, let call?):
            withdraw(at: now) { _, asked in asked == call }
        }
    }

    /// A message can name a subagent by its ID, which tells a person nothing.
    private func named(_ activity: AgentActivity) -> AgentActivity {
        guard activity.kind == .message, let name = helpers.first(where: { $0.id == activity.object })?.name else { return activity }
        return AgentActivity(kind: .message, object: name) ?? activity
    }

    private mutating func withdraw(at now: TurnMeter.Instant, _ isAnswered: (_ asker: String, _ call: String) -> Bool) {
        var waiting: [String: [String]] = [:]
        for (asker, calls) in askers {
            let open = calls.filter { !isAnswered(asker, $0) }
            if !open.isEmpty { waiting[asker] = open }
        }
        guard waiting != askers else { return }
        askers = waiting
        meter.keep(askers, at: now)
        if waiting.isEmpty { state = .working }
    }

    mutating func hideActivity() {
        activity = nil
        for index in helpers.indices { helpers[index].activity = nil }
    }

    /// The turn ended with these subagents still running in the background. The agent's own list
    /// settles any whose start or end was missed. Those still out may be waiting for an answer.
    mutating func awaitHelpers(_ ids: [String], at now: TurnMeter.Instant = .now) {
        helpers = ids.prefix(Self.helperLimit).map { id in helpers.first { $0.id == id } ?? AgentHelper(id: id) }
        activity = nil
        keepApprovals(askers, at: now)
        isAwaitingHelpers = true
        hasReplied = true
    }

    /// The turn may get another name without a prompt, as when someone has Claude Code send a waiting message
    /// now. A late step still has the former one.
    mutating func enter(_ turn: String?) {
        guard let turn, turn != self.turn, turn != formerTurn else { return }
        formerTurn = self.turn
        self.turn = turn
    }

    /// An event says where the agent runs, which changes when someone resumes the session elsewhere.
    mutating func move(to appID: String?, tty: String?) {
        guard let appID else { return }
        self.appID = appID
        self.tty = tty
    }

    /// Whether a prompt is part of this turn. One with another name means that the turn stopped without a word,
    /// as when the agent was killed, unless a subagent wakes the agent.
    func goesOn(with turn: String?) -> Bool {
        guard let turn else { return true }
        return turn == self.turn || hasReplied || (self.turn == nil && !helpers.isEmpty)
    }

    /// Another prompt before the turn has ended is part of it, so its monster and its time stay. The
    /// subagents are still at work, their requests open.
    mutating func goOn(turn: String? = nil, at now: TurnMeter.Instant = .now) {
        enter(turn)
        isAwaitingHelpers = false
        hasReplied = false
        isOnlyHelpers = false
        keepApprovals(askers, at: now)
    }

    private mutating func keepApprovals(_ open: [String: [String]], at now: TurnMeter.Instant) {
        askers = open.filter { asker, _ in helpers.contains { $0.id == asker } }
        meter.keep(askers, at: now)
        state = askers.isEmpty ? .working : .askedForApproval
    }

    /// Its walk to a place on the page. Whoever asks or waits for its subagents stands there at once.
    func walk(to place: QuestSpot) -> QuestWalk? {
        guard state == .working, !isAwaitingHelpers else { return nil }
        return departure.map { QuestWalk(from: $0.from, to: place, start: $0.at) }
    }

    /// Sessions waiting for approval first, then the most recent.
    static func ordered(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        sessions.sorted { lhs, rhs in
            lhs.state != rhs.state ? lhs.state == .askedForApproval : lhs.lastEvent > rhs.lastEvent
        }
    }

    /// "剛剛", "12 分鐘", "1 小時 5 分" or "2 天 3 小時", for how long ago something began or last happened.
    static func elapsed(since date: Date, now: Date, language: SettingsLanguage) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes < 1 { return language.text("剛剛") }
        if minutes < 60 { return language.format("%d 分鐘", minutes) }
        if minutes < 24 * 60 { return language.format("%d 小時 %d 分", minutes / 60, minutes % 60) }
        return language.format("%d 天 %d 小時", minutes / (24 * 60), minutes % (24 * 60) / 60)
    }
}
