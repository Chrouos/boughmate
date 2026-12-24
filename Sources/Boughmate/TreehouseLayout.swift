import Foundation

/// Where everyone sits in the treehouse. An agent on its own takes a branch; one with subagents
/// sits with them around a campfire. The tree grows a storey for every two agents on branches.
struct TreehouseLayout: Equatable {
    struct Place: Equatable, Identifiable {
        /// The session's ID.
        let id: String
        /// The middle of the animal and the line it stands on.
        let x: CGFloat
        let y: CGFloat
        /// Its subagents sit beside it at a campfire.
        let isCamp: Bool
        let source: NotchNotice.Source
        let isLeft: Bool
    }

    static let branchLimit = 6
    static let campLimit = 2
    /// The agent and this many subagents around one fire; the rest are a number.
    static let helperLimit = 4
    /// Narrower than this, the animals line up in a grid instead.
    static let minimumWidth: CGFloat = 480
    static let animalSize: CGFloat = 52
    static let helperSize: CGFloat = 36
    static let helperSpacing: CGFloat = 34
    private static let crownHeight: CGFloat = 50
    private static let storeyHeight: CGFloat = 88

    let width: CGFloat
    let storeys: Int
    let places: [Place]
    /// Sessions with no place left.
    let hidden: Int
    /// How many subagents fit beside a fire at this width.
    let helpersShown: Int

    var trunkX: CGFloat { width / 2 }
    var groundY: CGFloat { Self.crownHeight + CGFloat(storeys) * Self.storeyHeight }
    var height: CGFloat { groundY + (places.contains(where: \.isCamp) ? 106 : 30) }
    /// The bottom of the hollow, where an agent that finished sleeps.
    var hollowY: CGFloat { groundY - 44 }

    /// Order never changes with work: whoever began first sits first.
    init(sessions: some Collection<AgentSession>, width: CGFloat) {
        self.width = width
        let sorted = Self.ordered(sessions)
        let camps = Array(sorted.filter { !$0.helpers.isEmpty }.prefix(Self.campLimit))
        let campIDs = Set(camps.map(\.id))
        let others = sorted.filter { !campIDs.contains($0.id) }
        var seated = Array(others.prefix(Self.branchLimit))
        // Whoever waits for an answer always has a place, taken from the last one who does not.
        for asking in others.dropFirst(Self.branchLimit) where asking.state == .askedForApproval {
            guard let index = seated.lastIndex(where: { $0.state != .askedForApproval }) else { break }
            seated[index] = asking
        }
        hidden = others.count - seated.count
        storeys = max(1, (seated.count + 1) / 2)
        helpersShown = Int((width / 2 - 134) / Self.helperSpacing).clamped(to: 1...Self.helperLimit)

        let ground = Self.crownHeight + CGFloat(storeys) * Self.storeyHeight
        var places: [Place] = seated.enumerated().map { index, session in
            let storey = index / 2, isLeft = index % 2 == 0
            // Each storey leans in or out a little, so the tree is not a ladder.
            let reach = width * (storey % 2 == 0 ? 0.31 : 0.26)
            return Place(id: session.id, x: width / 2 + (isLeft ? -reach : reach),
                         y: ground - 34 - CGFloat(storey) * Self.storeyHeight - (isLeft ? 0 : 8),
                         isCamp: false, source: session.source, isLeft: isLeft)
        }
        for (index, session) in camps.enumerated() {
            // The first fire is on the right of the trunk, the second on the left.
            let middle = width / 2 + (index == 0 ? 1 : -1) * (width / 4 + 12)
            let helpers = CGFloat(min(session.helpers.count, helpersShown))
            let count: CGFloat = session.helpers.count > helpersShown ? 20 : 0
            places.append(Place(id: session.id, x: middle - (helpers * Self.helperSpacing + 32 + count) / 2, y: ground + 72,
                                isCamp: true, source: session.source, isLeft: index == 1))
        }
        self.places = places
    }

    /// In the order their turns began, so nobody moves because of what someone does.
    static func ordered(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        sessions.sorted { ($0.started, $0.id) < ($1.started, $1.id) }
    }

    static func fireX(_ camp: Place) -> CGFloat { camp.x + animalSize / 2 + 16 }
    static func helperX(_ camp: Place, _ index: Int) -> CGFloat {
        camp.x + animalSize / 2 + 32 + helperSpacing * (CGFloat(index) + 0.5)
    }
}

/// Which animal stands for whom.
enum TreehouseAnimal {
    static let all = ["chubbyCat", "campFox", "napBear", "waddlePenguin", "pondFrog", "nightOwl", "meadowRabbit",
                      "roundHedgehog", "snowSparrow"]

    /// The same name gives the same animal, today and after a restart, unless someone at work has
    /// it already; then the next free one.
    static func pick(for name: String, taken: Set<String> = []) -> String {
        // Swift's own hash changes with every launch.
        let hash = name.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let first = Int(hash % UInt32(all.count))
        let order = all.indices.map { all[(first + $0) % all.count] }
        return order.first { !taken.contains($0) } ?? order[0]
    }
}
