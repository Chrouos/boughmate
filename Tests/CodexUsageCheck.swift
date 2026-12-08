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
    }
}
