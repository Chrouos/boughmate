import Foundation

/// A Claude Code or Codex session that has started a turn and not finished it, as its hooks
/// last reported. Only hook events change it, so nothing is sampled in the background.
struct AgentSession: Equatable, Identifiable {
    enum State: Equatable {
        case working
        /// The last event asked for approval. No event says when it was answered, so this holds
        /// until the session's next event.
        case askedForApproval
    }

    /// "source:session", the same key a notice's `sessionID` uses.
    let id: String
    let source: NotchNotice.Source
    var project: String?
    /// The app the agent runs in, so the row can bring it forward.
    var appID: String?
    var state: State
    /// When the turn started; a session without an end event is dropped a while after this.
    let started: Date
    /// When the last event arrived.
    var lastEvent: Date
    /// What the agent itself is doing, until its next tool.
    var activity: AgentActivity?
    /// The subagents at work, in the order they were sent out.
    var helpers: [AgentHelper] = []
    /// The agent finished its turn while subagents it sent out still work in the background.
    var isAwaitingHelpers = false

    static let helperLimit = 32

    /// Takes in a step. An approval still waits for its answer: a step may come from another call
    /// or subagent running beside the one that asked.
    mutating func apply(_ step: AgentReport.Step) {
        switch step {
        case .using(let activity, nil):
            self.activity = activity
            // A finished subagent wakes its agent, which goes on without a new prompt.
            isAwaitingHelpers = false
        case .using(let activity, let helper?):
            guard let index = helpers.firstIndex(where: { $0.id == helper }) else { return }
            helpers[index].activity = activity
        case .helperStarted(let id, let name):
            guard helpers.count < Self.helperLimit, !helpers.contains(where: { $0.id == id }) else { return }
            helpers.append(AgentHelper(id: id, name: name))
        case .helperStopped(let id):
            helpers.removeAll { $0.id == id }
            // The agent wakes to read the last result, and its next Stop ends the session.
            if helpers.isEmpty { isAwaitingHelpers = false }
        }
    }

    mutating func hideActivity() {
        activity = nil
        for index in helpers.indices { helpers[index].activity = nil }
    }

    /// The turn ended with these subagents still running in the background. The agent's own list
    /// settles any whose start or end was missed.
    mutating func awaitHelpers(_ ids: [String]) {
        helpers = ids.prefix(Self.helperLimit).map { id in helpers.first { $0.id == id } ?? AgentHelper(id: id) }
        activity = nil
        state = .working
        isAwaitingHelpers = true
    }

    /// Sessions waiting for approval first, then the most recent.
    static func ordered(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        sessions.sorted { lhs, rhs in
            lhs.state != rhs.state ? lhs.state == .askedForApproval : lhs.lastEvent > rhs.lastEvent
        }
    }

    /// "剛剛", "12 分鐘" or "1 小時 5 分", for how long ago the last event came.
    static func elapsed(since date: Date, now: Date, language: SettingsLanguage) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes < 1 { return language.text("剛剛") }
        if minutes < 60 { return language.format("%d 分鐘", minutes) }
        return language.format("%d 小時 %d 分", minutes / 60, minutes % 60)
    }
}
