import AppKit

/// The settings snippets that connect Codex and Claude Code to this copy of Boughmate, so Settings
/// can copy them with the right executable path instead of sending people to the docs.
enum HookSetup {
    /// The running executable, quoted for the shell the agents run hook commands in.
    static func command(_ flag: String, executable: String? = Bundle.main.executableURL?.path) -> String {
        let path = executable ?? "/Applications/Boughmate.app/Contents/MacOS/Boughmate"
        return "'" + path.replacingOccurrences(of: "'", with: #"'\''"#) + "' " + flag
    }

    static func events(for source: NotchNotice.Source) -> [String] {
        switch source {
        case .codex: ["Stop", "PermissionRequest", "UserPromptSubmit", "SessionEnd", "Interrupt"]
        case .claude: ["Stop", "PermissionRequest", "UserPromptSubmit", "SessionEnd"]
        }
    }

    /// Where the snippet goes, as shown in Settings.
    static func configFile(for source: NotchNotice.Source) -> String {
        source == .codex ? "~/.codex/hooks.json" : "~/.claude/settings.json"
    }

    /// The `hooks` object for one agent, with every event Boughmate reads.
    static func hooks(for source: NotchNotice.Source, executable: String? = Bundle.main.executableURL?.path) -> String {
        var handler: [String: Any] = ["type": "command", "command": command(source.flag, executable: executable)]
        // Codex runs the hook in the background; Claude Code waits, so it gets a short limit.
        if source == .codex { handler["async"] = true } else { handler["timeout"] = 5 }
        var hooks: [String: Any] = [:]
        for event in events(for: source) {
            var group: [String: Any] = ["hooks": [handler]]
            if event == "PermissionRequest" { group["matcher"] = "*" }
            hooks[event] = [group]
        }
        return json(["hooks": hooks])
    }

    static func claudeStatusLine(executable: String? = Bundle.main.executableURL?.path) -> String {
        json(["statusLine": ["type": "command", "command": command(ClaudeUsage.flag, executable: executable)]])
    }

    // MARK: Writing the settings files

    /// Where each agent reads its hooks; Codex honours CODEX_HOME as its own CLI does.
    static func configURL(for source: NotchNotice.Source,
                          environment: [String: String] = ProcessInfo.processInfo.environment,
                          home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        switch source {
        case .codex:
            let codexHome = environment["CODEX_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? home.appendingPathComponent(".codex", isDirectory: true)
            return codexHome.appendingPathComponent("hooks.json")
        case .claude:
            return home.appendingPathComponent(".claude/settings.json")
        }
    }

    enum InstallState: Equatable {
        case notInstalled
        /// Boughmate's hooks are there, but some event is missing or points at another copy of the app.
        case outdated
        case installed
    }

    enum InstallError: Error, Equatable {
        /// The file exists but is not a JSON object, so it is left alone.
        case unreadable
        /// Claude Code already runs another status line command.
        case statusLineTaken
        case writeFailed
    }

    static func hookState(for source: NotchNotice.Source, file: URL,
                          executable: String? = Bundle.main.executableURL?.path) -> InstallState {
        guard let root = try? readObject(file), let hooks = root["hooks"] as? [String: Any] else { return .notInstalled }
        let expected = command(source.flag, executable: executable)
        var found = false
        var complete = true
        for event in events(for: source) {
            let commands = handlers(in: hooks[event]).compactMap { $0["command"] as? String }
            if commands.contains(where: { isBoughmateCommand($0, flag: source.flag) }) { found = true }
            if !commands.contains(expected) { complete = false }
        }
        return complete ? .installed : found ? .outdated : .notInstalled
    }

    /// Adds Boughmate's hooks to the agent's settings, keeping every other setting and hook.
    /// Earlier Boughmate hooks are replaced, so running it again never duplicates them.
    static func installHooks(for source: NotchNotice.Source, file: URL,
                             executable: String? = Bundle.main.executableURL?.path) throws {
        var root = try readObject(file) ?? [:]
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        var handler: [String: Any] = ["type": "command", "command": command(source.flag, executable: executable)]
        if source == .codex { handler["async"] = true } else { handler["timeout"] = 5 }
        for event in events(for: source) {
            var groups = (hooks[event] as? [[String: Any]] ?? []).compactMap { group -> [String: Any]? in
                var group = group
                let kept = (group["hooks"] as? [[String: Any]] ?? []).filter { handler in
                    !((handler["command"] as? String).map { isBoughmateCommand($0, flag: source.flag) } ?? false)
                }
                guard !kept.isEmpty else { return nil }
                group["hooks"] = kept
                return group
            }
            var group: [String: Any] = ["hooks": [handler]]
            if event == "PermissionRequest" { group["matcher"] = "*" }
            groups.append(group)
            hooks[event] = groups
        }
        root["hooks"] = hooks
        try write(root, to: file)
    }

    static func statusLineState(file: URL, executable: String? = Bundle.main.executableURL?.path) -> InstallState {
        guard let root = try? readObject(file),
              let current = (root["statusLine"] as? [String: Any])?["command"] as? String,
              isBoughmateCommand(current, flag: ClaudeUsage.flag) else { return .notInstalled }
        return current == command(ClaudeUsage.flag, executable: executable) ? .installed : .outdated
    }

    /// Sets Boughmate as Claude Code's status line, unless another status line is already set.
    static func installStatusLine(file: URL, executable: String? = Bundle.main.executableURL?.path) throws {
        var root = try readObject(file) ?? [:]
        if let current = root["statusLine"] as? [String: Any],
           !((current["command"] as? String).map { isBoughmateCommand($0, flag: ClaudeUsage.flag) } ?? false) {
            throw InstallError.statusLineTaken
        }
        root["statusLine"] = ["type": "command", "command": command(ClaudeUsage.flag, executable: executable)]
        try write(root, to: file)
    }

    private static func isBoughmateCommand(_ command: String, flag: String) -> Bool {
        guard command.hasSuffix(" " + flag) else { return false }
        let executable = String(command.dropLast(flag.count + 1))
        return shellUnquote(executable).map { URL(fileURLWithPath: $0).lastPathComponent == "Boughmate" } ?? false
    }

    /// Reads the single-quoted shell path emitted by command(_:executable:) for legacy installs.
    private static func shellUnquote(_ value: String) -> String? {
        guard value.first == "'", value.last == "'" else { return nil }
        let body = value.dropFirst().dropLast()
        var result = ""
        var index = body.startIndex
        while index < body.endIndex {
            if body[index...].hasPrefix(#"'\''"#) {
                result.append("'")
                index = body.index(index, offsetBy: 4)
            } else if body[index] == "'" {
                return nil
            } else {
                result.append(body[index])
                index = body.index(after: index)
            }
        }
        return result
    }

    private static func handlers(in groups: Any?) -> [[String: Any]] {
        (groups as? [[String: Any]] ?? []).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
    }

    /// The file's JSON object, or nil when there is no file yet.
    private static func readObject(_ file: URL) throws -> [String: Any]? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw InstallError.unreadable
        }
        if data.allSatisfy({ [0x20, 0x0A, 0x0D, 0x09].contains($0) }) { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InstallError.unreadable
        }
        return object
    }

    /// Keeps the first pre-install file beside it as `.boughmate-backup`.
    private static func write(_ object: [String: Any], to file: URL) throws {
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            let data = try JSONSerialization.data(withJSONObject: object, options: options)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                let backup = file.appendingPathExtension("boughmate-backup")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try FileManager.default.copyItem(at: file, to: backup)
                }
            }
            try (data + Data("\n".utf8)).write(to: file, options: .atomic)
        } catch {
            throw InstallError.writeFailed
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private static func json(_ object: [String: Any]) -> String {
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: options) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
