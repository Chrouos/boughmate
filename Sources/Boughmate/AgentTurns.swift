import Foundation

/// What the hooks have told of each agent session, by the keys of `agentSessions`: a turn is under way, or
/// its last one ended. Nothing is known of a session without an entry. Either nobody has heard of it, or it
/// went quiet in the middle of a turn, which does not mean that the turn has ended.
struct AgentTurns: Equatable {
    /// Only ever `working` or `idle`.
    private var activities: [String: DevServer.Activity] = [:]

    /// More sessions than a week brings. Each is a name and a date.
    static let limit = 256

    subscript(session: String) -> DevServer.Activity? { activities[session] }

    /// These sessions have a turn under way, and no others.
    mutating func setWorking(_ sessions: Set<String>) {
        activities = activities.filter { $0.value != .working || sessions.contains($0.key) }
        for session in sessions { activities[session] = .working }
    }

    /// A turn of the session ended. One that only closes has been idle since its last turn. Beyond the limit
    /// the longest idle are forgotten, except `kept`, since a server left for days is the one to point out.
    mutating func end(_ session: String, closes: Bool, at date: Date, keeping kept: Set<String>) {
        if closes, case .idle = activities[session] { return }
        activities[session] = .idle(since: date)
        guard activities.count > Self.limit else { return }
        let old = activities.compactMap { session, activity -> (session: String, since: Date)? in
            guard case .idle(let since) = activity, !kept.contains(session) else { return nil }
            return (session, since)
        }
        for entry in old.sorted(by: { $0.since < $1.since }).prefix(activities.count - Self.limit) {
            activities[entry.session] = nil
        }
    }
}
