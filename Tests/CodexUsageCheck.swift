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
        print("PASS Claude status line quota, sanitized cache, and retention on missing readings")
    }
}
