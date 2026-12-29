import Foundation

@main
enum CodexUsageCheck {
    static func main() async throws {
        if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "--record" {
            recordSessions(CommandLine.arguments[3], at: URL(fileURLWithPath: CommandLine.arguments[2]))
            return
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("codex")
        let server = #"""
        #!/bin/bash
        set -eu
        [[ "$1" == app-server ]]
        read -r initialize
        [[ "$initialize" == *'"method":"initialize"'* ]]
        if read -r -t 1 unexpected; then exit 1; fi
        printf '%s\n' '{"id":1,"result":{}}'
        read -r initialized
        read -r account
        read -r limits
        [[ "$initialized" == *'"method":"initialized"'* ]]
        [[ "$account" == *'"method":"account/read"'* ]]
        [[ "$limits" == *'"method":"account/rateLimits/read"'* ]]
        printf '%s\n' '{"method":"account/rateLimits/updated","params":{}}'
        printf '%s\n' '{"id":3,"result":{"rateLimits":{"primary":{"usedPercent":42,"windowDurationMins":300},"secondary":{"usedPercent":-1}}}}'
        printf '%s\n' '{"id":2,"result":{"account":{"type":"chatgpt","email":"example@example.com","planType":"plus"}}}'
        """#
        try server.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let snapshot = try CodexUsage.read(executable: executable.path)
        precondition(snapshot.accountAvailable && snapshot.account?.planType == "plus")
        precondition(snapshot.windows.count == 1 && snapshot.windows.first?.usedPercent == 42)
        precondition(snapshot.windows.first?.windowDurationMins == 300)
        print("PASS Codex app-server handshake, unordered replies, and invalid quota filtering")

        // Limits that could not be read are not limits that are empty.
        func read(account: String, limits: String?) throws -> CodexUsage.Snapshot {
            let replies = [#"{"id":2,"result":{"account":\#(account)}}"#, limits].compactMap { $0 }
            let script = """
            #!/bin/bash
            read -r line
            echo '{"id":1,"result":{}}'
            read -r line; read -r line; read -r line
            \(replies.map { "echo '\($0)'" }.joined(separator: "\n"))
            """
            let fake = directory.appendingPathComponent("codex-replies")
            try script.write(to: fake, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)
            return try CodexUsage.read(executable: fake.path)
        }
        let chatGPT = #"{"type":"chatgpt","email":"a@example.com","planType":"plus"}"#
        let failed = #"{"id":3,"error":{"code":-32603,"message":"offline"}}"#
        for limits in [failed, nil] {
            do {
                _ = try read(account: chatGPT, limits: limits)
                preconditionFailure("a signed-in account without its limits is a failed reading")
            } catch {
                precondition(error as? CodexUsage.Failure == .unavailable)
            }
            for account in ["null", #"{"type":"apiKey"}"#] {
                let snapshot = try read(account: account, limits: limits)
                precondition(snapshot.accountAvailable && snapshot.windows.isEmpty, "no limits to read without a ChatGPT account")
            }
        }
        let unlimited = try read(account: chatGPT, limits: #"{"id":3,"result":{"rateLimits":{}}}"#)
        precondition(unlimited.account?.type == "chatgpt" && unlimited.windows.isEmpty, "an account may have no limits")
        print("PASS Codex limits that fail to load are not shown as empty")

        // A launcher that needs a sibling program (like npm's `env node` script) works with Finder's short PATH.
        let launcherFolder = directory.appendingPathComponent("npm-bin", isDirectory: true)
        try FileManager.default.createDirectory(at: launcherFolder, withIntermediateDirectories: false)
        try FileManager.default.copyItem(at: executable, to: launcherFolder.appendingPathComponent("fake-node"))
        let launcher = launcherFolder.appendingPathComponent("codex")
        try "#!/bin/bash\nexec fake-node \"$@\"\n".write(to: launcher, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: launcher.path)
        let launched = try CodexUsage.read(executable: launcher.path, environment: ["PATH": "/usr/bin:/bin"],
                                           home: directory)
        precondition(launched.windows.first?.usedPercent == 42)

        let nvm = directory.appendingPathComponent(".nvm/versions/node", isDirectory: true)
        for version in ["v9.0.0", "v20.1.0", "v18.2.0"] {
            try FileManager.default.createDirectory(at: nvm.appendingPathComponent(version + "/bin"),
                                                    withIntermediateDirectories: true)
        }
        let search = CodexUsage.searchPath(environment: ["PATH": "/usr/bin:/opt/homebrew/bin"], home: directory)
        precondition(search.filter { $0 == "/opt/homebrew/bin" }.count == 1)
        let unsafeSearch = CodexUsage.searchPath(environment: ["PATH": ".:relative/bin::/usr/bin"], home: directory)
        precondition(unsafeSearch.allSatisfy { $0.hasPrefix("/") })
        precondition(search.filter { $0.contains(".nvm") }.map { URL(fileURLWithPath: $0).deletingLastPathComponent().lastPathComponent }
            == ["v20.1.0", "v18.2.0", "v9.0.0"])
        print("PASS Codex CLI found and launched from npm, Homebrew, and nvm folders")

        let file = directory.appendingPathComponent("claude-usage.json")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = Data(#"{"rate_limits":{"five_hour":{"used_percentage":0,"resets_at":1800000300},"seven_day":{"used_percentage":42.5}},"session_id":"private"}"#.utf8)
        let reported = try ClaudeUsage.parse(payload, now: now)
        precondition(reported != nil)
        if let reported { try ClaudeUsage.save(reported, at: file) }
        let claude = try ClaudeUsage.load(from: file)
        precondition(claude?.updatedAt == now)
        precondition(claude?.windows.map(\.usedPercent) == [0, 42.5])
        precondition(claude?.windows.map(\.windowDurationMins) == [300, 10_080])
        precondition(claude?.windows.first?.resetsAt == 1_800_000_300)
        let stored = try String(contentsOf: file, encoding: .utf8)
        precondition(!stored.contains("private"))
        let missing = try ClaudeUsage.parse(Data(#"{"rate_limits":{"five_hour":{"used_percentage":-1}}}"#.utf8), now: now)
        precondition(missing == nil, "a payload without limits gives nothing to save over the last reading")
        let malformedWindow = Data(#"{"rate_limits":{"five_hour":"invalid","seven_day":{"used_percentage":100,"resets_at":"invalid"}}}"#.utf8)
        let nextReading = try ClaudeUsage.parse(malformedWindow, now: now.addingTimeInterval(1))
        precondition(nextReading?.windows.map(\.usedPercent) == [100])
        precondition(nextReading?.windows.first?.resetsAt == nil)
        precondition(claude?.windows.first?.isExpired(at: now) == false)
        precondition(claude?.windows.first?.isExpired(at: now.addingTimeInterval(300)) == true)
        precondition(claude?.windows.last?.isExpired(at: now.addingTimeInterval(300)) == false)
        precondition(ClaudeUsage.statusLine(for: nil) == "Boughmate: usage not reported yet")
        precondition(ClaudeUsage.statusLine(for: nextReading) == "7d 0% remaining")
        precondition(ClaudeUsage.statusLine(for: claude, now: now.addingTimeInterval(300)) == "7d 58% remaining",
                     "a window that has reset drops out of the cached status line")
        let emptyLimits = try ClaudeUsage.parse(Data(#"{"rate_limits":{}}"#.utf8))
        precondition(emptyLimits == nil)
        let corruptCache = ClaudeUsage.Snapshot(updatedAt: now, windows: [
            AIUsageWindow(usedPercent: 1e100, windowDurationMins: 300, resetsAt: nil),
            AIUsageWindow(usedPercent: 42, windowDurationMins: 10_080, resetsAt: nil)
        ])
        try ClaudeUsage.save(corruptCache, at: file)
        let recovered = try ClaudeUsage.load(from: file)
        precondition(recovered?.windows.map(\.usedPercent) == [42])
        precondition(ClaudeUsage.statusLine(for: recovered, now: now) == "7d 58% remaining")
        // An idle session repeats the limits of its own last reply, which may be older than another session's.
        func reading(_ used: Double, resetsAt: Double, at date: Date) -> ClaudeUsage.Snapshot {
            ClaudeUsage.Snapshot(updatedAt: date, windows: [AIUsageWindow(usedPercent: used, windowDurationMins: 300, resetsAt: resetsAt)])
        }
        let reset = now.timeIntervalSince1970 + 3600
        let latest = reading(60, resetsAt: reset, at: now)
        let repeated = latest.updated(with: reading(40, resetsAt: reset, at: now + 60), now: now + 60)
        precondition(repeated.windows.map(\.usedPercent) == [60] && repeated.updatedAt == now,
                     "an older reading of the same window neither lowers the quota nor looks fresh")
        let lapsed = latest.updated(with: reading(90, resetsAt: now.timeIntervalSince1970 - 60, at: now + 60), now: now + 60)
        precondition(lapsed.windows.map(\.usedPercent) == [60], "a window that has already reset does not replace a live one")
        let used = latest.updated(with: reading(65, resetsAt: reset, at: now + 60), now: now + 60)
        precondition(used.windows.map(\.usedPercent) == [65] && used.updatedAt == now + 60)
        let restarted = latest.updated(with: reading(2, resetsAt: reset + 18_000, at: now + 60), now: now + 60)
        precondition(restarted.windows.map(\.usedPercent) == [2], "a new window starts low")
        let otherAccount = latest.updated(with: reading(5, resetsAt: reset - 600, at: now + 60), now: now + 60)
        precondition(otherAccount.windows.map(\.usedPercent) == [5], "another account's window shows at once")

        // Limits can drop before they reset. A session that has had a reply since it last reported is
        // believed; one that has not is repeating itself. The cache starts without marks, as an
        // earlier version wrote it.
        func report(_ session: String, _ used: Double, waited: Int, at offset: Double) throws -> ClaudeUsage.Snapshot {
            let payload = #"{"session_id":"\#(session)","cost":{"total_api_duration_ms":\#(waited)},"rate_limits":{"five_hour":{"used_percentage":\#(used),"resets_at":\#(reset)}}}"#
            return try ClaudeUsage.parse(Data(payload.utf8), now: now + offset)!
        }
        var cache = reading(98, resetsAt: reset, at: now)
        func receive(_ fresh: ClaudeUsage.Snapshot) throws {
            try ClaudeUsage.save(cache.updated(with: fresh, now: now + 60), at: file)
            cache = try ClaudeUsage.load(from: file)!
        }
        try receive(report("private-a", 11, waited: 100, at: 10))
        precondition(cache.windows.map(\.usedPercent) == [98], "an unknown session's lower reading may be old")
        try receive(report("private-a", 11, waited: 200, at: 20))
        precondition(cache.windows.map(\.usedPercent) == [11] && cache.updatedAt == now + 20,
                     "a new reply's lower reading replaces a quota that was cleared early")
        try receive(report("private-b", 98, waited: 500, at: 30))
        try receive(report("private-a", 12, waited: 300, at: 40))
        try receive(report("private-b", 98, waited: 500, at: 50))
        precondition(cache.windows.map(\.usedPercent) == [12] && cache.updatedAt == now + 40,
                     "an idle session cannot bring its old reading back")
        // Two sessions at work: each new reply may carry a reading a little behind the other's.
        cache = reading(85, resetsAt: reset, at: now)
        try receive(report("private-c", 88, waited: 100, at: 10))
        try receive(report("private-d", 91, waited: 100, at: 20))
        try receive(report("private-c", 89, waited: 200, at: 30))
        precondition(cache.windows.map(\.usedPercent) == [91] && cache.updatedAt == now + 20,
                     "a session catching up does not bring the other's newer reading down")
        try receive(report("private-c", 87, waited: 300, at: 40))
        precondition(cache.windows.map(\.usedPercent) == [87], "a session whose own reading fell saw the limit raised")
        try receive(report("private-c", 90, waited: 300, at: 45))
        precondition(cache.windows.map(\.usedPercent) == [90], "a new reading counts before the session's waiting time grows")
        // Marks an earlier version wrote say nothing of what each session read.
        let oldMark = String(decoding: try JSONEncoder().encode(ClaudeUsage.SessionMark(sessionID: "private-c", apiDuration: 1)), as: UTF8.self)
        let legacy = #"{"updatedAt":0,"windows":[{"usedPercent":91,"windowDurationMins":300,"resetsAt":\#(reset)}],"marks":[\#(oldMark)]}"#
        try Data(legacy.utf8).write(to: file)
        cache = try ClaudeUsage.load(from: file)!
        precondition(cache.marks?.count == 1)
        try receive(report("private-c", 89, waited: 2, at: 50))
        precondition(cache.windows.map(\.usedPercent) == [91])
        try receive(report("private-c", 12, waited: 3, at: 60))
        precondition(cache.windows.map(\.usedPercent) == [12])
        for index in 0..<40 { try receive(report("private-\(index)", 12, waited: 1, at: 60)) }
        precondition(cache.marks?.count == ClaudeUsage.Snapshot.maximumMarks)
        let marked = try String(contentsOf: file, encoding: .utf8)
        precondition(!marked.contains("private"))
        print("PASS Claude status line quota, sanitized cache, and nothing to save without limits")

        // A report that changes nothing is neither saved nor announced.
        let recorded = directory.appendingPathComponent("recorded/claude-usage.json")
        var saves = 0
        for _ in 0..<2 { _ = ClaudeUsage.record(statusPayload(session: "idle", used: 40), at: recorded) { saves += 1 } }
        precondition(saves == 1)
        let shown = ClaudeUsage.record(Data("{}".utf8), at: recorded) { saves += 1 }
        precondition(shown?.windows.map(\.usedPercent) == [40] && saves == 1, "without limits the last reading still shows")

        // Sessions report from processes of their own, at the same moment.
        let shared = directory.appendingPathComponent("shared.json")
        let writers = try (0..<4).map { index in
            let writer = Process(), start = Pipe()
            writer.executableURL = Bundle.main.executableURL
            writer.arguments = ["--record", shared.path, "\(index)"]
            writer.standardInput = start
            try writer.run()
            return (process: writer, start: start)
        }
        // Each waits for its input to close, so all of them are up before any begins.
        usleep(300_000)
        for writer in writers { try writer.start.fileHandleForWriting.close() }
        for writer in writers {
            writer.process.waitUntilExit()
            precondition(writer.process.terminationStatus == 0)
        }
        let together = try ClaudeUsage.load(from: shared)
        precondition(together?.marks?.count == 4 * sessionsPerWriter, "no process loses what another recorded")

        // A lock that cannot be made does not cost the reading.
        let unlocked = directory.appendingPathComponent("unlocked.json")
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("unlocked.json.lock"),
                                                withIntermediateDirectories: false)
        precondition(ClaudeUsage.record(statusPayload(session: "a", used: 7), at: unlocked) {} != nil &&
                     FileManager.default.fileExists(atPath: unlocked.path))
        print("PASS Claude status lines that report at once keep each other's readings")

        // A chained status line gets the same input, and its exit status is passed on.
        let received = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: received) }
        let statusInput = Data(#"{"rate_limits":{},"model":{"display_name":"Opus"}}"#.utf8)
        precondition(ClaudeUsage.runChained("cat > '\(received.path)'", input: statusInput) == 0)
        precondition((try? Data(contentsOf: received)) == statusInput, "the chained command reads the same input")
        precondition(ClaudeUsage.runChained("exit 3", input: statusInput) == 3)
        print("PASS chained status line gets the same input and keeps its exit status")

        // The Home card's single reading: the chosen service, unless a limit is close to running out.
        typealias Reading = (source: NotchNotice.Source, used: Double)
        let codexWeekly: Reading = (.codex, 49)
        let claudeWeekly: Reading = (.claude, 7)
        let lead = { (focus: AIUsageFocus, readings: [Reading], lastUsed: [NotchNotice.Source: Date]) in
            focus.lead(readings, lastUsed: lastUsed, source: \.source, usedPercent: \.used).map { "\($0.source)" }
        }
        let quiet = [codexWeekly, claudeWeekly]
        let claudeLast: [NotchNotice.Source: Date] = [.codex: now, .claude: now.addingTimeInterval(60)]
        precondition(lead(.recent, quiet, claudeLast) == "claude", "the service used last leads")
        precondition(lead(.recent, quiet, [.codex: now.addingTimeInterval(60), .claude: now]) == "codex")
        precondition(lead(.recent, quiet, [:]) == "codex", "before either is used, the tightest limit leads")
        precondition(lead(.tightest, quiet, claudeLast) == "codex")
        precondition(lead(.claude, quiet, [:]) == "claude")
        precondition(lead(.codex, quiet, claudeLast) == "codex")
        precondition(lead(.claude, [codexWeekly], claudeLast) == "codex", "a service without readings falls back")
        let codexNearlyOut: Reading = (.codex, 85)
        precondition(lead(.recent, [codexNearlyOut, claudeWeekly], claudeLast) == "codex",
                     "a limit close to running out leads over the chosen service")
        precondition(lead(.claude, [codexNearlyOut, claudeWeekly], [:]) == "codex")
        precondition(lead(.recent, [], claudeLast) == nil)
        print("PASS Home AI card leads with the chosen service and never hides a limit near running out")

        // Pace: one reading says when the quota runs out if use keeps its average so far.
        let readAt = Date(timeIntervalSince1970: 1_000_000)
        func window(used: Double, hoursIn: Double, length: Int = 300) -> AIUsageWindow {
            let start = readAt.timeIntervalSince1970 - hoursIn * 3600
            return AIUsageWindow(usedPercent: used, windowDurationMins: length, resetsAt: start + Double(length) * 60)
        }
        // 2 hours into 5, 80% used: 40% an hour, so the last 20% lasts 30 minutes, before the reset.
        let fast = window(used: 80, hoursIn: 2).runsOut(readAt: readAt)
        precondition(fast.map { abs($0.timeIntervalSince(readAt) - 1800) < 1 } == true)
        precondition(window(used: 30, hoursIn: 2).runsOut(readAt: readAt) == nil, "a pace that lasts past the reset says nothing")
        precondition(window(used: 10, hoursIn: 0.5).runsOut(readAt: readAt) == nil, "10% into the window is too early to judge")
        precondition(window(used: 0, hoursIn: 2).runsOut(readAt: readAt) == nil && window(used: 100, hoursIn: 2).runsOut(readAt: readAt) == nil)
        precondition(AIUsageWindow(usedPercent: 80, windowDurationMins: nil, resetsAt: 2_000_000).runsOut(readAt: readAt) == nil)
        precondition(AIUsageWindow(usedPercent: 80, windowDurationMins: 300, resetsAt: nil).runsOut(readAt: readAt) == nil)
        let format = CodexUsageFormat(language: .traditionalChinese)
        precondition(format.pace(runsOut: readAt.addingTimeInterval(1800), now: readAt) == "照目前速度約 30 分鐘後用完")
        precondition(format.pace(runsOut: readAt.addingTimeInterval(4200), now: readAt) == "照目前速度約 1 小時 10 分後用完")
        precondition(format.pace(runsOut: readAt.addingTimeInterval(3 * 86_400 + 7200), now: readAt) == "照目前速度約 3 天 2 小時後用完")
        precondition(format.pace(runsOut: readAt.addingTimeInterval(-60), now: readAt) == "照目前速度可能已用完",
                     "a run-out time already past by the time it is shown")
        precondition(window(used: 80, hoursIn: 2).pace(readAt: readAt).map { abs($0.percent - 40) < 0.01 && !$0.isDaily } == true)
        precondition(window(used: 20, hoursIn: 48, length: 10_080).pace(readAt: readAt).map { abs($0.percent - 10) < 0.01 && $0.isDaily } == true)
        precondition(window(used: 10, hoursIn: 0.5).pace(readAt: readAt) == nil)
        precondition(format.rate((40, false)) == "每小時 40%" && format.rate((0.5, true)) == "每天 0.5%")
        let fastWindow = window(used: 80, hoursIn: 2)
        precondition(NotchAIUsageView.paceCards(codex: [fastWindow], codexReadAt: readAt, claude: nil, now: readAt) == 1)
        precondition(NotchAIUsageView.paceCards(codex: [fastWindow], codexReadAt: nil, claude: nil, now: readAt) == 0)
        precondition(NotchAIUsageView.paceCards(codex: [], codexReadAt: readAt,
                                                claude: ClaudeUsage.Snapshot(updatedAt: readAt, windows: [fastWindow]),
                                                now: readAt.addingTimeInterval(4 * 3600)) == 0,
                     "an expired Claude reading shows no pace")
        precondition(NotchAIUsageView.contentHeight(paceCards: 2) ==
                     NotchAIUsageView.contentHeight + 2 * NotchAIUsageView.paceLineHeight)
        precondition(NotchAIUsageView.shortCards([[fastWindow], [fastWindow, fastWindow]], paceCards: 0) == 1 &&
                     NotchAIUsageView.shortCards([[fastWindow], []], paceCards: 1) == 0)
        precondition(NotchAIUsageView.contentHeight(paceCards: 0, shortCards: 2) == NotchAIUsageView.contentHeight - 80)
        print("PASS pace warns when the quota runs out before it resets, from one reading")

        // The glow takes each service's most used window and drops the ones that have reset.
        let clock = Date(timeIntervalSince1970: 1_000)
        func quota(_ used: Double, resetsAt: Double? = 2_000) -> AIUsageWindow {
            AIUsageWindow(usedPercent: used, windowDurationMins: 300, resetsAt: resetsAt)
        }
        precondition(UsageGlowModel.tones([[quota(20), quota(85)], [quota(95)]], now: clock) == [.warning, .critical])
        precondition(UsageGlowModel.tones([[quota(20), quota(95, resetsAt: 900)], []], now: clock) == [.ample])
        precondition(UsageGlowModel.tones([[quota(95, resetsAt: 900)]], now: clock).isEmpty)
        print("PASS usage glow colours each service by its most used live window")

        try await checkUsageHistory()
    }

    /// Counts sample logs in a folder of its own.
    private static func checkUsageHistory() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Boughmate.history." + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let claude = folder.appending(path: "claude/project"), codex = folder.appending(path: "codex")
        for logs in [claude, codex] { try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true) }
        var store = UsageHistoryStore()
        store.file = folder.appending(path: "saved/usage-history.json")
        store.claudeLogs = [folder.appending(path: "claude")]
        store.codexLogs = [codex, folder.appending(path: "archived")]
        let calendar = UsageHistory.dayCalendar(timeZone: TimeZone(secondsFromGMT: 8 * 3600)!)
        let now = ISO8601DateFormatter().date(from: "2026-12-29T04:00:00Z")!

        func reply(_ id: String, _ time: String, _ output: Int) -> String {
            #"{"type":"assistant","timestamp":"\#(time)","message":{"id":"\#(id)","usage":{"input_tokens":1,"cache_creation_input_tokens":9,"cache_read_input_tokens":5000,"output_tokens":\#(output)}}}"# + "\n"
        }
        func count(_ total: Int, _ time: String) -> String {
            #"{"timestamp":"\#(time)","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":\#(total)},"last_token_usage":{"input_tokens":100,"cached_input_tokens":60,"output_tokens":10}}}}"# + "\n"
        }
        func append(_ text: String, to file: URL) throws {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(text.utf8))
            try handle.close()
        }

        let session = claude.appending(path: "a.jsonl"), rollout = codex.appending(path: "rollout.jsonl")
        // 17:00 UTC is already the next day in UTC+8; each reply spans several lines.
        try (reply("one", "2026-12-27T15:00:00.123Z", 90) + reply("one", "2026-12-27T15:00:00.456Z", 90) +
             #"{"type":"user","message":{"content":"\"usage\":{"}}"# + "\n" + reply("two", "2026-12-27T17:00:00.000Z", 190))
            .write(to: session, atomically: true, encoding: .utf8)
        try (count(110, "2026-12-28T01:00:00.000Z") + count(110, "2026-12-28T01:00:05.000Z") + count(220, "2026-12-28T01:01:00.000Z"))
            .write(to: rollout, atomically: true, encoding: .utf8)
        var history = try await store.update(now: now, calendar: calendar)
        precondition(history.days == ["2026-12-27": .init(claude: 100, codex: 0), "2026-12-28": .init(claude: 200, codex: 100)],
                     "\(history.days)")

        // Half a line waits until the rest is written.
        let late = reply("three", "2026-12-29T01:00:00.000Z", 40)
        try append(String(late.prefix(60)), to: session)
        history = try await store.update(now: now, calendar: calendar)
        precondition(history.days["2026-12-29"] == nil)
        try append(String(late.dropFirst(60)), to: session)
        history = try await store.update(now: now, calendar: calendar)
        precondition(history.days["2026-12-29"]?.claude == 50)

        // A resumed session copies old replies, and an archived log moves; neither counts twice.
        try reply("one", "2026-12-27T15:00:00.123Z", 90).write(to: claude.appending(path: "b.jsonl"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: store.codexLogs[1], withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: rollout, to: store.codexLogs[1].appending(path: "rollout.jsonl"))
        let days = history.days
        history = try await store.update(now: now, calendar: calendar)
        precondition(history.days == days)

        // Deleted logs leave their days behind, even once their replies are forgotten.
        try FileManager.default.removeItem(at: session)
        let later = now.addingTimeInterval(90 * 86_400)
        history = try await store.update(now: later, calendar: calendar)
        precondition(history.days == days && history.counted.isEmpty && history.offsets.count == 2)
        try FileManager.default.moveItem(at: claude.appending(path: "b.jsonl"), to: claude.appending(path: "c.jsonl"))
        history = try await store.update(now: later, calendar: calendar)
        precondition(history.days == days, "a forgotten day is final")

        // An unreadable file is set aside instead of being overwritten.
        try Data("{".utf8).write(to: store.file)
        _ = try await store.update(now: now, calendar: calendar)
        let aside = try Data(contentsOf: store.file.appendingPathExtension("unreadable"))
        precondition(aside == Data("{".utf8))

        let summary = UsageHistorySummary(days: days, weeks: 4, now: now, calendar: calendar)!
        precondition(summary.total == 450 && summary.codex == 100 && summary.streak == 3 && summary.busiest.day.total == 300)
        precondition(summary.weeks.count == 4 && summary.weeks.allSatisfy { $0.count == 7 })
        let cells = summary.weeks.joined().compactMap { $0 }
        precondition(cells.last?.level == 1 && cells.filter { $0.level == 4 }.map(\.day.total) == [300])
        precondition(cells.first?.isBeforeRecord == true && cells.last?.isBeforeRecord == false)
        let nextDay = now.addingTimeInterval(86_400)
        precondition(UsageHistorySummary(days: days, weeks: 4, now: nextDay, calendar: calendar)?.streak == 3,
                     "a day not used yet keeps the streak")
        precondition(UsageHistorySummary(days: days, weeks: 4, now: nextDay + 86_400, calendar: calendar)?.streak == 0)
        precondition(UsageHistorySummary(days: [:], weeks: 4, now: now, calendar: calendar) == nil)
        let report = UsageReport(days: days, period: .week, service: .all, now: now, calendar: calendar)
        precondition(report.total == 450 && report.dayCount == 7 && report.dailyAverage == 64 && !report.isWeekly &&
                     report.rows.map(\.total) == [50, 300, 100] && report.bars.count == 4)
        precondition(UsageReport(days: days, period: .week, service: .codex, now: now, calendar: calendar).total == 100)
        let old = days.merging(["2026-08-01": UsageHistory.Day(claude: 7, codex: 0)]) { $1 }
        let whole = UsageReport(days: old, period: .all, service: .all, now: now, calendar: calendar)
        precondition(whole.isWeekly && whole.total == 457 && whole.bars.count == 3, "\(whole.bars)")
        print("PASS usage history counts each reply once, by local day, and outlives the logs")
    }

    private static let sessionsPerWriter = 8

    private static func statusPayload(session: String, used: Double) -> Data {
        Data(#"{"session_id":"\#(session)","cost":{"total_api_duration_ms":1},"rate_limits":{"five_hour":{"used_percentage":\#(used)}}}"#.utf8)
    }

    /// One of the processes the check starts to write the cache together.
    private static func recordSessions(_ writer: String, at file: URL) {
        _ = FileHandle.standardInput.readDataToEndOfFile()
        for index in 0..<sessionsPerWriter {
            _ = ClaudeUsage.record(statusPayload(session: "\(writer)-\(index)", used: 10), at: file) {}
        }
    }
}
