import Foundation

/// A turn that just finished: who won, against what and when. Whatever shows a win reads it from
/// here, so nothing about it can disagree with the rest.
struct QuestWin: Equatable, Identifiable {
    /// As the turn ended, with the level it reached.
    let session: AgentSession
    /// What it beat. A turn that ended without a tool met no monster.
    let foe: Foe?
    let at: Date
    /// When its session closed. It still celebrates, and then goes into the tent instead of resting in front.
    var closed: Date?
    /// The place it set out for home from, when the page has given it another since.
    var leftFrom: QuestLayout.Place?

    var id: String { session.id }
    /// A new level is celebrated a little longer, at the tent.
    var duration: TimeInterval { session.leveledUp ? 4 : 2.6 }
    var ends: Date { at.addingTimeInterval(duration) }

    /// When the animal turns for home, and when it gets there. The monster is gone by then.
    static let leaves: TimeInterval = 1.28
    static let arrives: TimeInterval = 2.45
    var turns: Date { at.addingTimeInterval(Self.leaves) }
    var home: Date { at.addingTimeInterval(Self.arrives) }

    /// How far home it has come from its place, or nil until it turns.
    func spot(from place: QuestSpot, at date: Date) -> QuestSpot? {
        date < turns ? nil : place.toward(.tent, date.timeIntervalSince(turns) / home.timeIntervalSince(turns))
    }
}

/// Who has the bed in front of the tent, and when. Whoever comes home takes it on arrival and keeps it
/// until the next one arrives or its own session closes; then it goes into the tent. The level over the
/// tent belongs to whoever has the bed.
struct QuestBed: Equatable {
    struct Stay: Equatable, Identifiable {
        let session: AgentSession
        let from: Date
        fileprivate(set) var until: Date

        var id: String { session.id }
    }

    private(set) var stays: [Stay] = []

    /// `rested` slept there before the first of the `wins`, which come in the order they were won.
    init(rested: AgentSession?, wins: [QuestWin]) {
        if let rested { stays.append(Stay(session: rested, from: .distantPast, until: .distantFuture)) }
        // Whoever closed on the way walks straight into the tent, and the bed stays as it was.
        for win in wins where win.closed.map({ $0 > win.home }) ?? true {
            if let last = stays.indices.last { stays[last].until = min(stays[last].until, win.home) }
            stays.append(Stay(session: win.session, from: win.home, until: win.closed ?? .distantFuture))
        }
    }

    func holder(at date: Date) -> Stay? { stays.last { $0.from <= date && date < $0.until } }

    /// When a winner goes into the tent; the distant future if it may stay in front.
    func goesIn(_ win: QuestWin) -> Date { stays.last { $0.id == win.id }?.until ?? win.home }
}

/// How often each monster was beaten, on this Mac and by nothing more than a count.
struct QuestBestiary: Equatable {
    private(set) var counts: [Foe: Int] = [:]

    init() {}

    /// What was saved, without monsters this version does not know.
    init(saved: [String: Any]) {
        for (name, count) in saved {
            if let foe = Foe(rawValue: name), let count = count as? Int, count > 0 { counts[foe] = count }
        }
    }

    var saved: [String: Int] { Dictionary(uniqueKeysWithValues: counts.map { ($0.key.rawValue, $0.value) }) }
    /// The kinds beaten at least once.
    var found: Int { counts.count }

    func count(_ foe: Foe) -> Int { counts[foe] ?? 0 }
    mutating func beat(_ foe: Foe) { counts[foe, default: 0] += 1 }
}
