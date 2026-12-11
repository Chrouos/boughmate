import Foundation

@main
enum CodexUsageCheck {
    static func main() throws {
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
        precondition(snapshot.windows.count == 1 && snapshot.mostUsed?.usedPercent == 42)
        precondition(snapshot.mostUsed?.windowDurationMins == 300)
        print("PASS Codex app-server handshake, unordered replies, and invalid quota filtering")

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
        try ClaudeUsage.record(payload, at: file, now: now)
        let claude = try ClaudeUsage.load(from: file)
        precondition(claude?.updatedAt == now)
        precondition(claude?.windows.map(\.usedPercent) == [0, 42.5])
        precondition(claude?.windows.map(\.windowDurationMins) == [300, 10_080])
        precondition(claude?.windows.first?.resetsAt == 1_800_000_300)
        let stored = try String(contentsOf: file, encoding: .utf8)
        precondition(!stored.contains("private"))
        try ClaudeUsage.record(Data(#"{"rate_limits":{"five_hour":{"used_percentage":-1}}}"#.utf8), at: file, now: now)
        let retained = try ClaudeUsage.load(from: file)
        precondition(retained?.windows.map(\.usedPercent) == [0, 42.5])
        let malformedWindow = Data(#"{"rate_limits":{"five_hour":"invalid","seven_day":{"used_percentage":100,"resets_at":"invalid"}}}"#.utf8)
        let nextReading = try ClaudeUsage.record(malformedWindow, at: file, now: now.addingTimeInterval(1))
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
        print("PASS Claude status line quota, sanitized cache, and retention on missing readings")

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
    }
}
