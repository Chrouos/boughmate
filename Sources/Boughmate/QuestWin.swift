import Foundation

/// A turn that just finished: who won and when. The monster and the end of the celebration follow
/// from those, so nothing about a win can disagree with the rest of it.
struct QuestWin: Equatable, Identifiable {
    /// As the turn ended, with the level it reached.
    let session: AgentSession
    let at: Date

    var id: String { session.id }
    var foe: Foe { .pick(for: session) }
    /// A new level is celebrated a little longer, at the tent.
    var duration: TimeInterval { session.leveledUp ? 4 : 2.6 }
    var ends: Date { at.addingTimeInterval(duration) }

    /// When the animal turns for home, and when it gets there. The monster is gone by then.
    static let leaves: TimeInterval = 1.28
    static let arrives: TimeInterval = 2.45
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
