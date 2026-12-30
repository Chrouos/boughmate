import Foundation

/// Where everyone stands on the quest page. An agent on its own fights a monster; one with subagents
/// leads them against a boss; one that has not touched a tool yet thinks by the campfire.
struct QuestLayout: Equatable {
    enum Role: Equatable { case solo, party, thinker }

    struct Place: Equatable, Identifiable {
        /// The session's ID.
        let id: String
        let role: Role
        /// The middle of the animal and the line it stands on.
        let x: CGFloat
        let y: CGFloat
        /// Further away, so smaller.
        let isBack: Bool
        /// The room its name has.
        let room: CGFloat
        /// How far off the monster stands.
        let reach: CGFloat

        var size: CGFloat { isBack ? 34 : QuestLayout.animalSize }
        var spot: QuestSpot { QuestSpot(point: CGPoint(x: x, y: y), size: size) }
        var foeX: CGFloat { x + reach }
        /// The middle of the fight, where the name goes.
        var middle: CGFloat { role == .thinker ? x : (x + foeX) / 2 }
    }

    static let soloLimit = 6
    static let partyLimit = 2
    /// The subagents drawn beside their agent; the name counts them all.
    static let helperLimit = 4
    /// Narrower than this, the animals line up in a grid instead.
    static let minimumWidth: CGFloat = 480
    static let animalSize: CGFloat = 42
    static let helperSize: CGFloat = 30
    static let height: CGFloat = 164
    static let horizon: CGFloat = 36
    /// The camp on the left, where agents rest and think.
    static let campWidth: CGFloat = 132
    static let fire = CGPoint(x: 104, y: 126)
    static let bed = CGPoint(x: 38, y: 112)
    static let bedSize: CGFloat = 30
    /// Where one sits and thinks.
    static let seat = CGPoint(x: 70, y: front - 2)
    static let chest = CGPoint(x: 120, y: 88)
    /// Across the page as a part of its width, since the road moves with it.
    static let merchant = (x: CGFloat(0.52), y: CGFloat(56))
    private static let front: CGFloat = 138
    /// High enough that its names clear the subagents in front.
    private static let back: CGFloat = 68
    /// Leaves a boss room to breathe fire between it and the party.
    private static let bossReach: CGFloat = 138

    /// Where those who finished before the one in the bed rest while nobody is at work, the latest by the fire.
    static func rests(width: CGFloat, count: Int) -> [CGPoint] {
        let field = width - campWidth - 8, room = restRoom(width: width)
        return (0..<max(0, min(count, room == 0 ? 0 : Int((field / room).rounded())))).map {
            CGPoint(x: campWidth + room * (CGFloat($0) + 0.5), y: 128)
        }
    }

    /// The width each has for its name, or 0 where none fits.
    static func restRoom(width: CGFloat) -> CGFloat {
        let field = width - campWidth - 8, fits = min(3, Int(field / 84))
        return fits > 0 ? field / CGFloat(fits) : 0
    }

    let width: CGFloat
    let places: [Place]
    /// Sessions with no place left.
    let hidden: Int
    /// Parties say what they do when nobody stands behind them.
    let hasBackRow: Bool

    var height: CGFloat { Self.height }

    /// Order never changes with work: whoever began first stands first. `thinking` names the
    /// sessions that wait by the fire; each keeps its place in the field for when it sets out.
    /// `winners`, in the order they won, have finished their turn and keep their places until they are home, so nobody moves
    /// up in the middle of a celebration, but they make room for one who asks, the first to win first.
    init(sessions: some Collection<AgentSession>, winners: [AgentSession] = [], width: CGFloat, thinking: Set<String> = []) {
        self.width = width
        let won = Set(winners.map(\.id))
        let sorted = Self.ordered(winners + sessions)
        let parties = Array(sorted.filter { !$0.helpers.isEmpty }.prefix(Self.partyLimit))
        let partyIDs = Set(parties.map(\.id))
        let others = sorted.filter { !partyIDs.contains($0.id) }
        // Column and row, scattered so a few agents do not stand in a line. A party takes the front.
        let slots: [(column: Int, isBack: Bool)] = switch parties.count {
        case 0: [(1, false), (2, true), (0, false), (0, true), (2, false), (1, true)]
        case 1: [(0, false), (1, true), (2, true), (0, true)]
        default: [(0, true), (2, true), (1, true)]
        }
        var standing = Array(others.prefix(slots.count))
        // Whoever waits for an answer always has a place, taken from the last one who does not.
        for asking in others.dropFirst(slots.count) where asking.state == .askedForApproval {
            guard let index = winners.lazy.compactMap({ winner in standing.firstIndex { $0.id == winner.id } }).first
                    ?? standing.lastIndex(where: { $0.state != .askedForApproval }) else { break }
            standing[index] = asking
        }
        hidden = others.filter { !won.contains($0.id) }.count - standing.filter { !won.contains($0.id) }.count

        let field = width - Self.campWidth - 8, cell = field / 3
        // Whoever sits there stays, also when one before it in line is called back to work.
        let thinker = standing.filter { thinking.contains($0.id) }.min { ($0.started, $0.id) < ($1.started, $1.id) }?.id
        var places: [Place] = zip(standing, slots).map { session, slot in
            if session.id == thinker {
                return Place(id: session.id, role: .thinker, x: Self.seat.x, y: Self.seat.y, isBack: false, room: 116, reach: 0)
            }
            // A few points off the grid, so nobody stands on a ruler.
            let shift: CGFloat = slot.isBack ? [6, -5, 3][slot.column] : [0, 4, -5][slot.column]
            let drop: CGFloat = slot.isBack ? [2, -4, 0][slot.column] : [0, -5, -2][slot.column]
            let middle = Self.campWidth + cell * (CGFloat(slot.column) + 0.5) + shift
            return Place(id: session.id, role: .solo, x: middle - (slot.isBack ? 22 : 27),
                         y: (slot.isBack ? Self.back : Self.front) + drop, isBack: slot.isBack, room: cell - 12,
                         reach: slot.isBack ? 44 : 54)
        }
        // On a narrow page the boss stands closer. The rest of a party's width is half an animal and half a boss.
        let reach = min(Self.bossReach, field / 2 - 50), span = reach + 47
        for (index, session) in parties.enumerated() {
            // The first party stands on the right, the second on the left.
            let left = Self.campWidth + (index == 0 ? field / 2 : 0) + (field / 2 - span) / 2
            places.append(Place(id: session.id, role: .party, x: left + Self.animalSize / 2, y: Self.front - 4,
                                isBack: false, room: field / 2 - 8, reach: reach))
        }
        self.places = places
        hasBackRow = places.contains(where: \.isBack)
    }

    /// In the order their turns began, so nobody moves because of what someone does.
    static func ordered(_ sessions: some Collection<AgentSession>) -> [AgentSession] {
        sessions.sorted { ($0.inLineSince ?? $0.started, $0.id) < ($1.inLineSince ?? $1.started, $1.id) }
    }

    /// Subagents stand in two loose columns between their agent and the boss.
    static func helper(_ party: Place, _ index: Int) -> CGPoint {
        let spots: [(CGFloat, CGFloat)] = [(31, -14), (45, 7), (62, -14), (76, 7)]
        let spot = spots[index % spots.count]
        return CGPoint(x: party.x + spot.0, y: party.y + spot.1)
    }

    /// The same text gives the same number after a restart, which Swift's own hash does not.
    static func hash(_ text: String) -> UInt32 {
        text.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }
}

/// A spot on the page where an animal can be, and how large it is there.
struct QuestSpot: Equatable {
    /// The middle of the animal and the line it stands on.
    let point: CGPoint
    let size: CGFloat

    static let tent = Self(point: QuestLayout.bed, size: QuestLayout.bedSize)
    static let fire = Self(point: QuestLayout.seat, size: QuestLayout.animalSize)

    /// The spot a share of the way, from 0 to 1, to another.
    func toward(_ other: Self, _ share: Double) -> Self {
        let share = CGFloat(min(1, max(0, share)))
        func between(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * share }
        return Self(point: CGPoint(x: between(point.x, other.point.x), y: between(point.y, other.point.y)), size: between(size, other.size))
    }
}

/// An animal on its way to its place. Whatever belongs to it there waits until it arrives.
struct QuestWalk: Equatable {
    let from: QuestSpot
    let to: QuestSpot
    let start: Date

    /// Further takes longer, but nobody is kept waiting for a walk.
    var duration: TimeInterval { min(1.5, 0.6 + hypot(to.point.x - from.point.x, to.point.y - from.point.y) / 400) }
    var ends: Date { start.addingTimeInterval(duration) }

    func spot(at date: Date) -> QuestSpot { from.toward(to, date.timeIntervalSince(start) / duration) }
}

/// Which animal stands for whom.
enum QuestAnimal {
    static let all = ["chubbyCat", "campFox", "napBear", "waddlePenguin", "pondFrog", "nightOwl", "meadowRabbit",
                      "roundHedgehog", "snowSparrow", "floppyDog", "borderCollie", "samoyed",
                      "calicoCat", "tabbyCat", "tuxedoCat"]

    /// The same name gives the same animal, today and after a restart, unless someone at work has
    /// it already; then the next free one.
    static func pick(for name: String, taken: Set<String> = []) -> String {
        let first = Int(QuestLayout.hash(name) % UInt32(all.count))
        let order = all.indices.map { all[(first + $0) % all.count] }
        return order.first { !taken.contains($0) } ?? order[0]
    }
}

/// A project's level, from the turns its agents finished. Only finished turns count, so it says
/// something true, and nothing on the page pretends to know how far a turn has come.
enum QuestLevel {
    static func level(wins: Int) -> Int { 1 + Int(Double(max(0, wins)).squareRoot()) }
    /// How many more turns the next level takes.
    static func turnsLeft(wins: Int) -> Int { level(wins: wins) * level(wins: wins) - max(0, wins) }
    /// How much of the way from this level to the next is done, from 0 up to 1.
    static func share(wins: Int) -> Double {
        let level = level(wins: wins)
        return 1 - Double(turnsLeft(wins: wins)) / Double(2 * level - 1)
    }
    /// Saved in place of the project's name.
    static func key(_ project: String) -> String { String(QuestLayout.hash(project), radix: 16) }
}

/// Something small in the scenery, drawn anew each time a turn starts. It means nothing about the work.
enum QuestEvent: CaseIterable {
    case chest, shootingStar, merchant

    /// Most turns bring nothing, so that something stays a surprise.
    static func roll(_ number: Int = .random(in: 0..<12)) -> Self? {
        allCases.indices.contains(number) ? allCases[number] : nil
    }
}
