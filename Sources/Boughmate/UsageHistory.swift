import Foundation

/// Tokens used on each day, added up from the logs Claude Code and Codex keep on this Mac.
///
/// Claude Code deletes its logs after about a month, so the daily totals are saved here. Each log is
/// read from where the last reading stopped, and only its token counts and times are kept.
struct UsageHistory: Codable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        var claude = 0
        var codex = 0
        var total: Int { claude + codex }
    }

    /// Totals by local day, as "2026-12-29".
    var days: [String: Day] = [:]
    /// How far each log has been read, by path.
    var offsets: [String: UInt64] = [:]
    /// Replies already counted, by day. Claude Code writes a reply on several lines and copies it into
    /// resumed sessions, and Codex moves a log when its session is archived.
    var counted: [String: Set<UInt64>] = [:]
    /// Days before this one are final, since their replies are no longer remembered.
    var finalBefore: String?

    static let rememberedDays = 60

    // MARK: Counting

    struct Entry {
        let id: String
        let timestamp: String
        let tokens: Int
    }

    mutating func count(_ entry: Entry, on day: String, for source: NotchNotice.Source) {
        guard entry.tokens > 0, day >= finalBefore ?? "",
              counted[day, default: []].insert(Self.hash(entry.id)).inserted else { return }
        switch source {
        case .claude: days[day, default: Day()].claude += entry.tokens
        case .codex: days[day, default: Day()].codex += entry.tokens
        }
    }

    mutating func forgetReplies(before day: String) {
        guard day > finalBefore ?? "" else { return }
        counted = counted.filter { $0.key >= day }
        finalBefore = day
    }

    /// FNV-1a, because Swift's own hashes change on every launch.
    static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }

    // MARK: Log lines

    /// Reading the cache again costs little and would outweigh everything else by twenty to one, so
    /// it is left out for both services.
    static func claudeEntry(_ line: Data) -> Entry? {
        guard let root = object(line), root["type"] as? String == "assistant",
              let timestamp = root["timestamp"] as? String,
              let message = root["message"] as? [String: Any], let id = message["id"] as? String,
              let usage = message["usage"] as? [String: Any] else { return nil }
        let tokens = ["input_tokens", "cache_creation_input_tokens", "output_tokens"].reduce(0) { $0 + number(usage[$1]) }
        return Entry(id: id, timestamp: timestamp, tokens: tokens)
    }

    /// Codex repeats its last count when only the limits change; the running total tells them apart.
    static func codexEntry(_ line: Data, log: String) -> Entry? {
        guard let root = object(line), let timestamp = root["timestamp"] as? String,
              let payload = root["payload"] as? [String: Any], payload["type"] as? String == "token_count",
              let info = payload["info"] as? [String: Any],
              let total = info["total_token_usage"] as? [String: Any],
              let last = info["last_token_usage"] as? [String: Any] else { return nil }
        let input = max(0, number(last["input_tokens"]) - number(last["cached_input_tokens"]))
        return Entry(id: "\(log)|\(number(total["total_tokens"]))", timestamp: timestamp,
                     tokens: input + number(last["output_tokens"]))
    }

    private static func object(_ line: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
    }

    private static func number(_ value: Any?) -> Int { max(0, value as? Int ?? 0) }

    // MARK: Days

    static func key(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The Gregorian calendar in this Mac's time zone, so keys sort by date whatever calendar is in use.
    static func dayCalendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }
}

/// What the page shows, worked out from the daily totals.
struct UsageHistorySummary: Equatable, Sendable {
    struct Cell: Equatable, Sendable {
        let date: Date
        let day: UsageHistory.Day
        /// 0 for an unused day, then 1 to 4 by quarter of the used days shown.
        let level: Int
        /// Before the first day on record, when nothing is known.
        let isBeforeRecord: Bool
    }

    /// Weeks from the oldest, each with seven days; days still to come are nil.
    let weeks: [[Cell?]]
    let claude: Int
    let codex: Int
    let firstDay: Date
    let streak: Int
    let busiest: Cell
    var total: Int { claude + codex }

    /// Nil when nothing has been used.
    init?(days: [String: UsageHistory.Day], weeks count: Int, now: Date, calendar: Calendar = UsageHistory.dayCalendar()) {
        let used = days.filter { $0.value.total > 0 }
        guard let first = used.keys.min(), let firstDate = UsageHistory.date(first, calendar: calendar),
              let top = used.max(by: { ($0.value.total, $0.key) < ($1.value.total, $1.key) }),
              let topDate = UsageHistory.date(top.key, calendar: calendar),
              let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return nil }
        let today = calendar.startOfDay(for: now)
        let dates = (0..<count).map { column in
            (0..<7).map { calendar.date(byAdding: .day, value: (column - count + 1) * 7 + $0, to: week)! }
        }
        let shown = dates.joined().compactMap { used[UsageHistory.key($0, calendar: calendar)]?.total }.sorted()
        func cell(_ date: Date) -> Cell {
            let key = UsageHistory.key(date, calendar: calendar)
            let day = used[key] ?? .init()
            let rank = shown.firstIndex { $0 >= day.total } ?? 0
            // The busiest day shown is always the brightest, even with only a few days on record.
            let level = day.total == 0 ? 0 : day.total == shown.last ? 4 : 1 + rank * 4 / shown.count
            return Cell(date: date, day: day, level: level, isBeforeRecord: key < first)
        }
        weeks = dates.map { $0.map { $0 > today ? nil : cell($0) } }
        claude = used.values.reduce(0) { $0 + $1.claude }
        codex = used.values.reduce(0) { $0 + $1.codex }
        firstDay = firstDate
        busiest = Cell(date: topDate, day: top.value, level: 4, isBeforeRecord: false)
        // Today still counts as unbroken before its first reply.
        var day = used[UsageHistory.key(today, calendar: calendar)] == nil
            ? calendar.date(byAdding: .day, value: -1, to: today)! : today
        var length = 0
        while used[UsageHistory.key(day, calendar: calendar)] != nil {
            length += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        streak = length
    }
}

/// Where the logs and the saved totals are.
struct UsageHistoryStore: Sendable {
    var file = URL.applicationSupportDirectory.appending(path: "Boughmate/usage-history.json")
    var claudeLogs = [FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects")]
    var codexLogs: [URL] = {
        let home = CodexUsage.codexHome(environment: ProcessInfo.processInfo.environment,
                                        home: FileManager.default.homeDirectoryForCurrentUser)
        return [home.appending(path: "sessions"), home.appending(path: "archived_sessions")]
    }()

    func load() throws -> UsageHistory {
        do {
            return try JSONDecoder().decode(UsageHistory.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return UsageHistory()
        } catch is DecodingError {
            // Kept aside rather than overwritten: it may hold months whose logs are gone.
            let aside = file.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            try FileManager.default.moveItem(at: file, to: aside)
            return UsageHistory()
        }
    }

    private func save(_ history: UsageHistory) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(history).write(to: file, options: .atomic)
    }

    @concurrent
    func saved() async throws -> UsageHistory { try load() }

    /// Adds what the logs gained since the last reading. Cancelling keeps what was read so far.
    @concurrent
    func update(now: Date = .now, calendar: Calendar = UsageHistory.dayCalendar()) async throws -> UsageHistory {
        let before = try load()
        var history = before
        var clock = DayClock(calendar: calendar)
        var present = Set<String>()
        for (source, folders) in [(NotchNotice.Source.claude, claudeLogs), (.codex, codexLogs)] {
            for log in folders.flatMap(Self.logs) where !Task.isCancelled {
                present.insert(log.path)
                read(log, source, into: &history, clock: &clock)
            }
        }
        if !Task.isCancelled {
            history.offsets = history.offsets.filter { present.contains($0.key) }
            if let cutoff = calendar.date(byAdding: .day, value: -UsageHistory.rememberedDays, to: now) {
                history.forgetReplies(before: UsageHistory.key(cutoff, calendar: calendar))
            }
        }
        if history != before { try save(history) }
        return history
    }

    private static func logs(in folder: URL) -> [URL] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return files?.compactMap { $0 as? URL }.filter { $0.pathExtension == "jsonl" } ?? []
    }

    private static let chunk = 4 << 20

    private func read(_ log: URL, _ source: NotchNotice.Source, into history: inout UsageHistory, clock: inout DayClock) {
        guard let handle = try? FileHandle(forReadingFrom: log) else { return }
        defer { try? handle.close() }
        var offset = history.offsets[log.path] ?? 0
        guard let size = try? handle.seekToEnd(), size != offset else { return }
        // A log shorter than before was rewritten; replies already counted are skipped.
        if size < offset { offset = 0 }
        guard (try? handle.seek(toOffset: offset)) != nil else { return }
        let marker = Data((source == .claude ? #""usage":{"# : #""token_count""#).utf8)
        let name = log.lastPathComponent
        var rest = Data()
        var isDone = false
        while !isDone, !Task.isCancelled {
            autoreleasepool {
                guard let data = try? handle.read(upToCount: Self.chunk), !data.isEmpty else { isDone = true; return }
                rest.append(data)
                // The last line may still be being written, so it waits for its line break.
                guard let end = rest.lastIndex(of: 0x0A) else { return }
                var position = rest.startIndex
                while position < end, let found = rest.range(of: marker, in: position..<end) {
                    let start = rest[position..<found.lowerBound].lastIndex(of: 0x0A).map { $0 + 1 } ?? position
                    let stop = rest[found.upperBound...end].firstIndex(of: 0x0A) ?? end
                    let line = Data(rest[start..<stop])
                    let entry = source == .claude ? UsageHistory.claudeEntry(line) : UsageHistory.codexEntry(line, log: name)
                    if let entry, let day = clock.day(entry.timestamp) { history.count(entry, on: day, for: source) }
                    position = stop + 1
                }
                offset += UInt64(end + 1 - rest.startIndex)
                rest = Data(rest[(end + 1)...])
            }
        }
        history.offsets[log.path] = offset
    }

    /// Turns UTC timestamps into local days, remembering each minute since lines come in bursts.
    private struct DayClock {
        let calendar: Calendar
        private let formatter = ISO8601DateFormatter()
        private var days: [Substring: String] = [:]

        init(calendar: Calendar) { self.calendar = calendar }

        mutating func day(_ timestamp: String) -> String? {
            let minute = timestamp.prefix(16)
            if let day = days[minute] { return day }
            guard timestamp.hasSuffix("Z"), let date = formatter.date(from: minute + ":00Z") else { return nil }
            let day = UsageHistory.key(date, calendar: calendar)
            days[minute] = day
            return day
        }
    }
}
