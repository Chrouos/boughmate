import Foundation

/// What finished turns took, in seconds.
struct TurnTime: Codable, Equatable {
    var working: TimeInterval = 0
    /// Requests for approval that were open, from asking to an answer whose moment is known.
    var waiting: TimeInterval = 0
    /// From a request to the first sign that someone had answered it in the agent's own window. A result
    /// comes only after the approved command has run, so this holds some waiting and some work, and nobody
    /// can tell how much of each. It counts as neither.
    var untimed: TimeInterval = 0

    static func + (first: Self, second: Self) -> Self {
        Self(working: first.working + second.working, waiting: first.waiting + second.waiting,
             untimed: first.untimed + second.untimed)
    }
}

/// Measures one turn while its events come in: at work, or with requests for approval open. Several
/// requests open at once count once, and one open request makes the whole turn wait.
struct TurnMeter: Equatable {
    /// Stands still while the Mac sleeps, which `Date` does not.
    typealias Instant = SuspendingClock.Instant

    private struct Request: Equatable {
        let asker: String
        let call: String
        let from: Instant
    }

    private var time = TurnTime()
    /// Everything before this is in `time`. After it the turn works, or has had a request open all along.
    private var since: Instant
    private var requests: [Request] = []
    /// When, since then, a request was certainly unanswered. In order, and none touches the next.
    private var waits: [Range<Instant>] = []

    init(at start: Instant = .now) { since = start }

    mutating func ask(_ asker: String, _ call: String, at now: Instant) {
        if requests.isEmpty {
            time.working += Self.seconds(since, now)
            since = now
        }
        requests.append(Request(asker: asker, call: call, from: now))
    }

    /// This request had no answer until now.
    mutating func waited(_ asker: String, _ call: String, until now: Instant) {
        guard var from = requests.last(where: { $0.asker == asker && $0.call == call })?.from else { return }
        while let last = waits.last, last.upperBound >= from {
            from = min(from, last.lowerBound)
            waits.removeLast()
        }
        waits.append(from..<now)
    }

    /// Only these requests, the calls by asker, may still be open. The others were answered by now, and
    /// unless `waited` said until when, no one knows since when.
    mutating func keep(_ open: [String: [String]], at now: Instant) {
        settle(at: now) { open[$0.asker]?.contains($0.call) != true }
    }

    /// Calls made side by side start within moments of each other.
    static let sideBySide = Duration.seconds(10)

    /// The asker took another step. One that comes this long after its request is not from a call made
    /// beside it, so the agent went on and the request is over. Codex tells of a refusal in no other way.
    mutating func stepped(_ asker: String, at now: Instant) {
        settle(at: now) { $0.asker == asker && $0.from.duration(to: now) >= Self.sideBySide }
    }

    /// What the turn took if it ends now.
    func finished(at now: Instant) -> TurnTime {
        var meter = self
        meter.keep([:], at: now)
        meter.time.working += Self.seconds(meter.since, now)
        return meter.time
    }

    private mutating func settle(at now: Instant, _ isOver: (Request) -> Bool) {
        guard !requests.isEmpty else { return }
        requests.removeAll(where: isOver)
        guard requests.isEmpty else { return }
        let waiting = waits.reduce(0) { $0 + Self.seconds($1.lowerBound, $1.upperBound) }
        time.waiting += waiting
        time.untimed += max(0, Self.seconds(since, now) - waiting)
        waits = []
        since = now
    }

    private static func seconds(_ from: Instant, _ to: Instant) -> TimeInterval { from.duration(to: to) / .seconds(1) }
}
