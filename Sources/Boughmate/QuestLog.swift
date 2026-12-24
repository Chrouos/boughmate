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
        /// What its turns took. Nil when none of them was timed, as in a log from before turns were.
        var time: TurnTime?
    }

    struct Day: Equatable, Identifiable {
        /// 0 is the day the calendar begins its week with.
        let id: Int
        /// What the turns that finished on it took, or nil without any.
        let time: TurnTime?
        let isToday: Bool
    }

    struct Week: Codable, Equatable {
        let start: Date
        var projects: [String: Entry] = [:]
        /// By the day the turns finished on, as in `Day.id`. Nil in a log from before turns were timed.
        var days: [Int: TurnTime]?

        var wins: Int { projects.values.reduce(0) { $0 + $1.wins } }
        var time: TurnTime? {
            projects.values.compactMap(\.time).reduce(nil as TurnTime?) { ($0 ?? TurnTime()) + $1 }
        }
        /// The busiest projects first.
        var ranked: [(name: String, entry: Entry)] {
            projects.map { (name: $0.key, entry: $0.value) }.sorted { ($1.entry.wins, $0.name) < ($0.entry.wins, $1.name) }
        }

        /// The seven days in the calendar's own order, with `date` as today if it falls in this week.
        func chart(at date: Date = .now, calendar: Calendar = .current) -> [Day] {
            let today = QuestLog.weekStart(date, calendar).map { QuestLog.isSame($0, start) } == true ? QuestLog.day(date, calendar) : nil
            return (0..<7).map { Day(id: $0, time: days?[$0], isToday: $0 == today) }
        }
    }

    private(set) var latest: Week?

    mutating func record(_ project: String, animal: String, from: Int, level: Int, time: TurnTime,
                         at date: Date = .now, calendar: Calendar = .current) {
        guard let start = Self.weekStart(date, calendar) else { return }
        var week = latest.flatMap { Self.isSame($0.start, start) ? $0 : nil } ?? Week(start: start)
        var entry = week.projects[project] ?? Entry(wins: 0, from: from, level: level, animal: animal)
        entry.wins += 1
        entry.level = level
        entry.time = (entry.time ?? TurnTime()) + time
        week.projects[project] = entry
        week.days = (week.days ?? [:]).merging([Self.day(date, calendar): time], uniquingKeysWith: +)
        latest = week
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

    /// By the weekday's name: a week can begin with a day of 23 hours, so counting hours would be a day off.
    private static func day(_ date: Date, _ calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
    }
}
