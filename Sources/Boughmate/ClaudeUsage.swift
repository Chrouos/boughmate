import CryptoKit
import Foundation

struct AIUsageWindow: Codable, Equatable {
    let usedPercent: Double
    let windowDurationMins: Int?
    let resetsAt: Double?

    func isExpired(at date: Date) -> Bool {
        guard let resetsAt else { return false }
        return resetsAt <= date.timeIntervalSince1970
    }

    /// The share of the window that must pass before its pace says anything: right after a
    /// reset, one busy minute would read as running out within the hour.
    static let paceWarmUp = 0.15

    /// Percent of the quota used per hour, or per day for windows longer than one, on average so far.
    /// Nil on the same terms as `runsOut`, except that a pace that lasts still counts.
    func pace(readAt: Date) -> (percent: Double, isDaily: Bool)? {
        guard let resetsAt, let minutes = windowDurationMins, minutes > 0, usedPercent > 0 else { return nil }
        let length = Double(minutes) * 60
        let elapsed = readAt.timeIntervalSince1970 - (resetsAt - length)
        guard elapsed >= length * Self.paceWarmUp, elapsed < length else { return nil }
        let isDaily = minutes > 24 * 60
        return (usedPercent / elapsed * (isDaily ? 86_400 : 3600), isDaily)
    }

    /// When the quota would run out if use went on at the window's average pace so far, as of
    /// the reading taken at `readAt`. Nil when that comes after the reset, or the window is too
    /// young, already spent, or missing its length or reset time. One reading is enough, so
    /// nothing is sampled to make this.
    func runsOut(readAt: Date) -> Date? {
        guard let resetsAt, let minutes = windowDurationMins, minutes > 0,
              usedPercent > 0, usedPercent < 100 else { return nil }
        let reset = Date(timeIntervalSince1970: resetsAt)
        let length = Double(minutes) * 60
        let elapsed = readAt.timeIntervalSince(reset.addingTimeInterval(-length))
        guard elapsed >= length * Self.paceWarmUp, elapsed < length else { return nil }
        let runsOut = readAt.addingTimeInterval((100 - usedPercent) * elapsed / usedPercent)
        return runsOut < reset ? runsOut : nil
    }
}

/// Claude Code's limits, as it reports them to its status line command. That command saves them to a
/// file and tells the running app to read it.
enum ClaudeUsage {
    static let flag = "--claude-usage"
    /// Followed by the person's own status line command, which runs after the limits are recorded.
    static let chainFlag = "--chain"
    static let updated = Notification.Name("local.boughmate.claude.usage")

    /// How long a session had waited for replies when it last reported, and what it reported. The
    /// time grows with every reply, so with the same reading too the session is only repeating itself.
    struct SessionMark: Codable, Equatable {
        /// A digest, so the cache never holds the session's own identifier.
        let session: String
        let apiDuration: Double
        /// A cache from an earlier version has none.
        var windows: [AIUsageWindow]?

        init(sessionID: String, apiDuration: Double) {
            session = SHA256.hash(data: Data(sessionID.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
            self.apiDuration = apiDuration
        }

        /// What this session last said about the same window, before the same reset.
        func reading(of window: AIUsageWindow) -> AIUsageWindow? {
            windows?.first { $0.windowDurationMins == window.windowDurationMins && $0.resetsAt == window.resetsAt }
        }
    }

    struct Snapshot: Codable, Equatable {
        static let maximumMarks = 32
        /// Replies that cross between sessions differ by a few points; a quota cleared early drops further.
        static let clearedDrop = 20.0

        let updatedAt: Date
        let windows: [AIUsageWindow]
        /// The sessions that reported, latest last. A cache from an earlier version has none.
        var marks: [SessionMark]?

        /// This reading brought up to date with one a session just sent. An idle session repeats
        /// the limits of its own last reply, so one known to repeat itself is left out. Limits can be
        /// raised or cleared before they reset, so a session known to have had a reply since it last
        /// reported may lower a reading, but sessions at work side by side also report a little out
        /// of order.
        func updated(with fresh: Snapshot, now: Date = .now) -> Snapshot {
            let known = marks ?? []
            guard let mark = fresh.marks?.last else { return merged(with: fresh, last: nil, now: now).marking(nil, in: known) }
            let last = known.first { $0.session == mark.session }
            if let last, mark.apiDuration == last.apiDuration, last.windows == nil || mark.windows == last.windows { return self }
            return merged(with: fresh, last: last, now: now).marking(mark, in: known)
        }

        private func marking(_ mark: SessionMark?, in known: [SessionMark]) -> Snapshot {
            var result = self
            result.marks = mark.map { mark in
                Array((known.filter { $0.session != mark.session } + [mark]).suffix(Self.maximumMarks))
            } ?? known
            return result
        }

        /// A window with less used before the same reset is older than what is stored, unless the
        /// session's own reading fell or the drop is too large for that. `last` is the session's
        /// previous report, when it has one. A window that has already reset is always older.
        private func merged(with fresh: Snapshot, last: SessionMark?, now: Date) -> Snapshot {
            func isOlder(_ window: AIUsageWindow, than stored: AIUsageWindow) -> Bool {
                guard window.resetsAt != nil, window.resetsAt == stored.resetsAt,
                      window.usedPercent < stored.usedPercent else { return false }
                guard let last else { return true }
                let fell = last.reading(of: window).map { window.usedPercent < $0.usedPercent } ?? false
                return !fell && stored.usedPercent - window.usedPercent <= Self.clearedDrop
            }
            var hasNews = false
            let merged = fresh.windows.map { window in
                if let stored = windows.first(where: { $0.windowDurationMins == window.windowDurationMins }),
                   !stored.isExpired(at: now), window.isExpired(at: now) || isOlder(window, than: stored) {
                    return stored
                }
                hasNews = true
                return window
            }
            return hasNews ? Snapshot(updatedAt: fresh.updatedAt, windows: merged) : self
        }
    }

    private struct StatusLine: Decodable {
        let rate_limits: Limits?
        let mark: SessionMark?

        private enum CodingKeys: String, CodingKey { case rate_limits, session_id, cost }

        private struct Cost: Decodable { let total_api_duration_ms: Double }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            rate_limits = try values.decodeIfPresent(Limits.self, forKey: .rate_limits)
            if let session = try? values.decode(String.self, forKey: .session_id),
               let cost = try? values.decode(Cost.self, forKey: .cost) {
                mark = SessionMark(sessionID: session, apiDuration: cost.total_api_duration_ms)
            } else {
                mark = nil
            }
        }

        struct Limits: Decodable {
            let fiveHour: Window?
            let sevenDay: Window?

            private enum CodingKeys: String, CodingKey {
                case fiveHour = "five_hour"
                case sevenDay = "seven_day"
            }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                fiveHour = try? values.decode(Window.self, forKey: .fiveHour)
                sevenDay = try? values.decode(Window.self, forKey: .sevenDay)
            }
        }

        struct Window: Decodable {
            let usedPercent: Double
            let resetsAt: Double?

            private enum CodingKeys: String, CodingKey {
                case usedPercent = "used_percentage"
                case resetsAt = "resets_at"
            }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                usedPercent = try values.decode(Double.self, forKey: .usedPercent)
                resetsAt = try? values.decode(Double.self, forKey: .resetsAt)
            }

            func usage(duration: Int) -> AIUsageWindow? {
                guard (0...100).contains(usedPercent) else { return nil }
                return AIUsageWindow(usedPercent: usedPercent, windowDurationMins: duration,
                                     resetsAt: resetsAt.flatMap { $0 > 0 ? $0 : nil })
            }
        }
    }

    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "Boughmate/claude-usage.json")
    }

    static func load(from file: URL = file) throws -> Snapshot? {
        do {
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: file))
            let windows = snapshot.windows.filter { (0...100).contains($0.usedPercent) }
            return windows.isEmpty ? nil : Snapshot(updatedAt: snapshot.updatedAt, windows: windows, marks: snapshot.marks)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    /// The limits in one status line payload, or nil when it carries none.
    static func parse(_ input: Data, now: Date = .now) throws -> Snapshot? {
        let status = try JSONDecoder().decode(StatusLine.self, from: input)
        let limits = status.rate_limits
        let windows = [limits?.fiveHour?.usage(duration: 300), limits?.sevenDay?.usage(duration: 10_080)]
            .compactMap { $0 }
        guard !windows.isEmpty else { return nil }
        var mark = status.mark
        mark?.windows = windows
        return Snapshot(updatedAt: now, windows: windows, marks: mark.map { [$0] })
    }

    static func save(_ snapshot: Snapshot, at file: URL = file) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
    }

    /// How long a status line waits for another session's to finish recording.
    private static let lockWait = Duration.seconds(1)

    /// Several sessions report at once, each in a process of its own, so one at a time reads the
    /// cache and writes it back. Without the lock the reading is still worth taking.
    private static func withLock<T>(beside file: URL, _ body: () -> T) -> T {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The cache itself is replaced on every write, so the lock needs a file that stays.
        let fd = open(file.path + ".lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return body() }
        // Closing the file lets go of the lock.
        defer { close(fd) }
        let deadline = ContinuousClock.now + lockWait
        while flock(fd, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK || errno == EINTR, ContinuousClock.now < deadline {
            usleep(5_000)
        }
        return body()
    }

    /// Takes one payload into the cache and returns the reading to show. `didSave` runs only when
    /// the cache changed.
    static func record(_ input: Data, at file: URL = file, didSave: () -> Void) -> Snapshot? {
        let (current, saved) = withLock(beside: file) { () -> (Snapshot?, Bool) in
            let stored = try? load(from: file)
            guard let fresh = try? parse(input) else { return (stored, false) }
            let updated = stored?.updated(with: fresh) ?? fresh
            guard updated != stored else { return (stored, false) }
            do {
                try save(updated, at: file)
                return (updated, true)
            } catch {
                FileHandle.standardError.write(Data("Boughmate could not save Claude Code usage.\n".utf8))
                return (updated, false)
            }
        }
        if saved { didSave() }
        return current
    }

    static let contextReported = Notification.Name("local.boughmate.claude.context")

    /// How much room a session has before Claude Code compacts it, in percent. `left` is missing while
    /// nobody knows, as right after it was compacted. Nil when the payload says nothing about it.
    static func context(in input: Data) -> [String: String]? {
        guard let status = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              let session = status["session_id"] as? String, !session.isEmpty,
              let window = status["context_window"] as? [String: Any] else { return nil }
        var info = ["session": session]
        if let used = window["used_percentage"] as? Double, used.isFinite {
            info["left"] = String(Int((100 - min(100, max(0, used))).rounded()))
        }
        return info
    }

    /// Runs as Claude Code's status line command. With a chained status line, that command's output
    /// and exit status are Claude Code's; otherwise Boughmate always prints a line, so the status line
    /// never goes blank when a reply carries no limits or the cache cannot be written.
    static func runStatusLine(input: Data, chained: String? = nil) {
        let usage = record(input) {
            DistributedNotificationCenter.default().postNotificationName(updated, object: nil, deliverImmediately: true)
        }
        if let context = context(in: input) {
            DistributedNotificationCenter.default().postNotificationName(contextReported, object: nil, userInfo: context,
                                                                         deliverImmediately: true)
        }
        if let chained, let status = runChained(chained, input: input) { exit(status) }
        print(statusLine(for: usage))
    }

    /// Runs the person's own status line with the same input, in Claude Code's folder and
    /// environment, its output going straight to Claude Code. Nil when the shell cannot start.
    static func runChained(_ command: String, input: Data) -> Int32? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        let stdin = Pipe()
        process.standardInput = stdin
        do { try process.run() } catch { return nil }
        // A status line payload is a few kilobytes, well inside the pipe's buffer, so writing
        // cannot block even when the command never reads it.
        try? stdin.fileHandleForWriting.write(contentsOf: input)
        try? stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    /// Readings from a window that has already reset are left out, since they no longer apply.
    static func statusLine(for snapshot: Snapshot?, now: Date = .now) -> String {
        let windows = snapshot?.windows.filter { !$0.isExpired(at: now) } ?? []
        guard !windows.isEmpty else { return "Boughmate: usage not reported yet" }
        return windows.map { window in
            let period = window.windowDurationMins == 300 ? "5h" : "7d"
            let remaining = Int((100 - window.usedPercent).rounded())
            return "\(period) \(remaining)% remaining"
        }.joined(separator: " · ")
    }
}
