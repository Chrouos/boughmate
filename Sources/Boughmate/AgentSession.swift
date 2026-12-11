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
