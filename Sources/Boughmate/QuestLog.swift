import Foundation

/// The turns each project finished in the latest week with any, for the quest page when nobody is at work.
/// It is written only when a turn finishes and read only when the page shows.
struct QuestLog: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var wins: Int
        /// The level the project began the week with, and the one it has now.
        let from: Int
        var level: Int
        let animal: String
    }

    struct Week: Codable, Equatable {
        let start: Date
        var projects: [String: Entry] = [:]

        var wins: Int { projects.values.reduce(0) { $0 + $1.wins } }
        /// The busiest projects first.
        var ranked: [(name: String, entry: Entry)] {
            projects.map { (name: $0.key, entry: $0.value) }.sorted { ($1.entry.wins, $0.name) < ($0.entry.wins, $1.name) }
        }
    }

    private(set) var latest: Week?

    mutating func record(_ project: String, animal: String, from: Int, level: Int, at date: Date = .now, calendar: Calendar = .current) {
        guard let start = Self.weekStart(date, calendar) else { return }
        if latest.map({ Self.isSame($0.start, start) }) != true { latest = Week(start: start) }
        var entry = latest?.projects[project] ?? Entry(wins: 0, from: from, level: level, animal: animal)
        entry.wins += 1
        entry.level = level
        latest?.projects[project] = entry
    }

    /// This week, or last week until this one has something to show.
    func shown(at date: Date = .now, calendar: Calendar = .current) -> (week: Week, isLast: Bool)? {
        guard let latest, let start = Self.weekStart(date, calendar) else { return nil }
        if Self.isSame(latest.start, start) { return (latest, false) }
        return calendar.date(byAdding: .weekOfYear, value: 1, to: latest.start).map { Self.isSame($0, start) } == true ? (latest, true) : nil
    }

    /// Another time zone begins the same week some hours apart.
    private static func isSame(_ first: Date, _ second: Date) -> Bool { abs(first.timeIntervalSince(second)) < 86_400 }

    private static func weekStart(_ date: Date, _ calendar: Calendar) -> Date? {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start
    }
}
