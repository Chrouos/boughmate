import Foundation

struct HomeLayout: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case music, cpu, memory, battery, thermal, disk, network, codex, timer, calendar, keepAwake

        enum Group: CaseIterable { case media, system, ai, tools }

        var group: Group {
            switch self {
            case .music: .media
            case .cpu, .memory, .battery, .thermal, .disk, .network: .system
            case .codex: .ai
            case .timer, .calendar, .keepAwake: .tools
            }
        }

        /// The fewest columns the card can shrink to. One column holds a short reading under the
        /// icon; free disk space with its unit and the two network rates need two.
        var minimumWidth: Int {
            switch self {
            case .cpu, .memory, .battery, .thermal, .timer, .codex, .music, .calendar, .keepAwake: 1
            case .disk, .network: 2
            }
        }

        /// Read from SystemStatus, so showing the card starts sampling.
        var isSystem: Bool { group == .system }

        var id: Self { self }

        var title: String {
            switch self {
            case .music: "音樂"
            case .cpu: "CPU"
            case .memory: "記憶體"
            case .battery: "電池"
            case .thermal: "散熱"
            case .disk: "磁碟"
            case .network: "網路"
            case .codex: "AI 額度"
            case .timer: "計時器"
            case .calendar: "行事曆"
            case .keepAwake: "保持喚醒"
            }
        }

        var icon: String {
            switch self {
            case .music: "music.note"
            case .cpu: "cpu"
            case .memory: "memorychip"
            case .battery: "battery.50percent"
            case .thermal: "thermometer.medium"
            case .disk: "internaldrive"
            case .network: "network"
            case .codex: "gauge.with.dots.needle.50percent"
            case .timer: "timer"
            case .calendar: "calendar"
            case .keepAwake: "cup.and.saucer"
            }
        }
    }

    static let columns = 6
    static let rows = 6
    /// The width a new card starts at.
    static let defaultWidth = 2
    static let maximumHeight = 3

    struct Card: Codable, Equatable, Identifiable {
        let kind: Kind
        var column = 0
        var row = 0
        var width = HomeLayout.defaultWidth
        var height = 1
        var id: Kind { kind }

        func overlaps(_ other: Self) -> Bool {
            column < other.column + other.width && other.column < column + width &&
                row < other.row + other.height && other.row < row + height
        }

        var fitsGrid: Bool {
            (kind.minimumWidth...HomeLayout.columns).contains(width) &&
                (1...HomeLayout.maximumHeight).contains(height) &&
                (0...(HomeLayout.columns - width)).contains(column) &&
                (0...(HomeLayout.rows - height)).contains(row)
        }
    }

    private(set) var cards: [Card] = []

    init(cards: [Card] = [
        Card(kind: .music, width: 6),
        Card(kind: .cpu, row: 1, width: 3),
        Card(kind: .memory, column: 3, row: 1, width: 3)
    ]) {
        for card in cards where card.fitsGrid && !self.cards.contains(where: {
            $0.kind == card.kind || $0.overlaps(card)
        }) {
            self.cards.append(card)
        }
    }

    private enum CodingKeys: String, CodingKey { case cards }

    private struct LossyCard: Decodable {
        let card: Card?
        init(from decoder: Decoder) throws { card = try? Card(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Decode card by card so one unknown kind (after a downgrade, say) drops only that card.
        if let cards = try? container.decode([LossyCard].self, forKey: .cards),
           cards.contains(where: { $0.card != nil }) || cards.isEmpty {
            self.init(cards: cards.compactMap(\.card))
            return
        }

        struct LegacyCard: Decodable {
            let kind: Kind
            let isWide: Bool
        }
        let oldCards = try container.decode([LegacyCard].self, forKey: .cards)
        var migrated: [Card] = []
        var column = 0
        var row = 0
        for card in oldCards {
            let width = card.isWide ? Self.columns : Self.columns / 2
            if column + width > Self.columns {
                column = 0
                row += 1
            }
            migrated.append(Card(kind: card.kind, column: column, row: row, width: width))
            column += width
        }
        self.init(cards: migrated)
    }

    var occupiedRows: Int { cards.map { $0.row + $0.height }.max() ?? 0 }

    /// Moves every card up by the number of empty rows above the first one, so the panel does
    /// not open with a blank band once editing ends.
    mutating func removeLeadingEmptyRows() {
        guard let top = cards.map(\.row).min(), top > 0 else { return }
        for index in cards.indices { cards[index].row -= top }
    }

    var hasRoom: Bool {
        availablePositions(for: Card(kind: .music), among: cards).first != nil
    }

    mutating func add(_ kind: Kind) {
        guard !cards.contains(where: { $0.kind == kind }),
              let position = availablePositions(for: Card(kind: kind), among: cards).first else { return }
        cards.append(position)
    }

    /// Adds a card where it was dropped, moving overlapping cards aside, or at the first free cell if that fails.
    @discardableResult
    mutating func insert(_ kind: Kind, column: Int, row: Int) -> Bool {
        guard !cards.contains(where: { $0.kind == kind }),
              let fallback = availablePositions(for: Card(kind: kind), among: cards).first else { return false }
        var target = Card(kind: kind)
        target.column = min(max(0, column), Self.columns - target.width)
        target.row = min(max(0, row), Self.rows - target.height)
        let previous = cards
        cards.append(fallback)
        if !place(target) { cards = previous + [fallback] }
        return true
    }

    mutating func remove(_ kind: Kind) {
        cards.removeAll { $0.kind == kind }
    }

    @discardableResult
    mutating func place(_ target: Card) -> Bool {
        guard target.fitsGrid, let original = cards.first(where: { $0.kind == target.kind }) else { return false }
        guard original != target else { return true }
        let neighbours = cards.filter { $0.kind != target.kind }
        var arranged = [target] + neighbours.filter { !$0.overlaps(target) }
        for card in neighbours.filter({ $0.overlaps(target) }) {
            let positions = availablePositions(for: card, among: arranged)
            let replacement = positions.first { $0.column == original.column && $0.row == original.row } ??
                positions.min {
                    abs($0.column - card.column) + abs($0.row - card.row) <
                        abs($1.column - card.column) + abs($1.row - card.row)
                }
            guard let replacement else { return false }
            arranged.append(replacement)
        }
        cards = cards.compactMap { card in arranged.first { $0.kind == card.kind } }
        return true
    }

    private func availablePositions(for card: Card, among occupied: [Card]) -> [Card] {
        (0...(Self.rows - card.height)).flatMap { row in
            (0...(Self.columns - card.width)).compactMap { column in
                var candidate = card
                candidate.column = column
                candidate.row = row
                return occupied.contains { $0.overlaps(candidate) } ? nil : candidate
            }
        }
    }
}
