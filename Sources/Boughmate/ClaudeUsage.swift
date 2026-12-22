import Foundation

struct AIUsageWindow: Codable {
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

enum ClaudeUsage {
    static let flag = "--claude-usage"
    /// Followed by the person's own status line command, which runs after the limits are recorded.
    static let chainFlag = "--chain"
    static let updated = Notification.Name("local.boughmate.claude.usage")

    struct Snapshot: Codable {
        let updatedAt: Date
        let windows: [AIUsageWindow]

        /// This reading brought up to date with one a session just sent. An idle session repeats
        /// the limits of its own last reply, so a window that has already reset, or one with less
        /// used before the same reset, is older than what is stored and is left out.
        func updated(with fresh: Snapshot, now: Date = .now) -> Snapshot {
            var hasNews = false
            let merged = fresh.windows.map { window in
                if let stored = windows.first(where: { $0.windowDurationMins == window.windowDurationMins }),
                   !stored.isExpired(at: now), window.isExpired(at: now) ||
                    (window.resetsAt != nil && window.resetsAt == stored.resetsAt && window.usedPercent < stored.usedPercent) {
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
            return windows.isEmpty ? nil : Snapshot(updatedAt: snapshot.updatedAt, windows: windows)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    /// The limits in one status line payload, or nil when it carries none.
    static func parse(_ input: Data, now: Date = .now) throws -> Snapshot? {
        let limits = try JSONDecoder().decode(StatusLine.self, from: input).rate_limits
        let windows = [limits?.fiveHour?.usage(duration: 300), limits?.sevenDay?.usage(duration: 10_080)]
            .compactMap { $0 }
        return windows.isEmpty ? nil : Snapshot(updatedAt: now, windows: windows)
    }

    static func save(_ snapshot: Snapshot, at file: URL = file) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
    }

    /// Runs as Claude Code's status line command. With a chained status line, that command's output
    /// and exit status are Claude Code's; otherwise Boughmate always prints a line, so the status line
    /// never goes blank when a reply carries no limits or the cache cannot be written.
    static func runStatusLine(input: Data, chained: String? = nil) {
        let stored = try? load()
        let fresh = (try? parse(input)).map { stored?.updated(with: $0) ?? $0 }
        if let fresh {
            do {
                try save(fresh)
                DistributedNotificationCenter.default().postNotificationName(updated, object: nil, deliverImmediately: true)
            } catch {
                FileHandle.standardError.write(Data("Boughmate could not save Claude Code usage.\n".utf8))
            }
        }
        if let chained, let status = runChained(chained, input: input) { exit(status) }
        print(statusLine(for: fresh ?? stored))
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
