import AppKit

/// The settings snippets that connect Codex and Claude Code to this copy of Boughmate, so Settings
/// can copy them with the right executable path instead of sending people to the docs.
enum HookSetup {
    /// The running executable, quoted for the shell the agents run hook commands in.
    static func command(_ flag: String, executable: String? = Bundle.main.executableURL?.path) -> String {
        quoted(executable ?? installedExecutable) + " " + flag
    }

    private static let installedExecutable = "/Applications/Boughmate.app/Contents/MacOS/Boughmate"

    /// Claude Code's status line command. A status line the person already had is handed the same
    /// input after Boughmate records the limits, so it keeps showing what it showed before.
    static func statusLineCommand(chaining chained: String?, executable: String? = Bundle.main.executableURL?.path) -> String {
        let command = command(ClaudeUsage.flag, executable: executable)
        return chained.map { command + " " + ClaudeUsage.chainFlag + " " + quoted($0) } ?? command
    }

    /// One shell word that the shell reads back as `text`.
    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    static func events(for source: NotchNotice.Source) -> [String] {
        switch source {
        case .codex: ["Stop", "PermissionRequest", "UserPromptSubmit", "SessionEnd", "Interrupt"] + stepEvents + ["PostToolUse"]
        // Claude Code sends no Stop when Esc or an API error ends the turn, only one of these two.
        case .claude: ["Stop", "PermissionRequest", "UserPromptSubmit", "SessionEnd", "Interrupt", "StopFailure"]
            + stepEvents + ["PostToolBatch"]
        }
    }

    /// What the agents page shows inside a turn. They come with every tool, so they never hold an agent up.
    private static let stepEvents = ["PreToolUse", "SubagentStart", "SubagentStop"]

    /// The handler Boughmate registers for one event. Most events are news: Codex runs them in
    /// the background and Claude Code gets a short limit. An approval waits for an answer from the
    /// notch, so the agent waits for it, a little longer than Boughmate does.
    static func handler(for source: NotchNotice.Source, event: String,
                        executable: String? = Bundle.main.executableURL?.path) -> [String: Any] {
        var handler: [String: Any] = ["type": "command", "command": command(source.flag, executable: executable)]
        if event == "PermissionRequest" {
            handler["timeout"] = AgentApproval.hookTimeout(for: source)
        } else if stepEvents.contains(event) || event.hasPrefix("PostTool") || (source == .codex && event != "SessionEnd") {
            // Codex runs SessionEnd hooks in step whatever they say, and warns about an async one.
            handler["async"] = true
        } else {
            handler["timeout"] = 5
        }
        return handler
    }

    private static func group(for source: NotchNotice.Source, event: String, executable: String?) -> [String: Any] {
        var group: [String: Any] = ["hooks": [handler(for: source, event: event, executable: executable)]]
        if event == "PermissionRequest" { group["matcher"] = "*" }
        return group
    }

    /// The `hooks` object for one agent, with every event Boughmate reads.
    static func hooks(for source: NotchNotice.Source, executable: String? = Bundle.main.executableURL?.path) -> String {
        var hooks: [String: Any] = [:]
        for event in events(for: source) {
            hooks[event] = [group(for: source, event: event, executable: executable)]
        }
        return json(["hooks": hooks])
    }

    static func claudeStatusLine(executable: String? = Bundle.main.executableURL?.path) -> String {
        json(["statusLine": ["type": "command", "command": command(ClaudeUsage.flag, executable: executable)]])
    }

    // MARK: Writing the settings files

    /// Where each agent reads its hooks.
    static func configURL(for source: NotchNotice.Source,
                          environment: [String: String] = ProcessInfo.processInfo.environment,
                          home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        switch source {
        case .codex:
            return CodexUsage.codexHome(environment: environment, home: home).appendingPathComponent("hooks.json")
        case .claude:
            return home.appendingPathComponent(".claude/settings.json")
        }
    }

    enum InstallState: Equatable {
        case notInstalled
        /// Boughmate's hooks are there, but some event is missing, listed twice, set up the way an
        /// earlier version wrote it, or points at another copy of the app.
        case outdated
        case installed
    }

    enum InstallError: Error, Equatable {
        /// The file exists but is not a JSON object, so it is left alone.
        case unreadable
        /// Claude Code's status line is set, but not as a command Boughmate can hand its input on to.
        case statusLineTaken
        /// macOS is running a temporary copy of the app, so a command pointing at it would break.
        case translocated
        case writeFailed
    }

    static func hookState(for source: NotchNotice.Source, file: URL,
                          executable: String? = Bundle.main.executableURL?.path) -> InstallState {
        guard let root = try? readObject(file), let hooks = root["hooks"] as? [String: Any] else { return .notInstalled }
        var found = false
        var complete = true
        for event in events(for: source) {
            let own = handlers(in: hooks[event]).filter { handler in
                (handler["command"] as? String).map { isBoughmateCommand($0, flag: source.flag) } ?? false
            }
            if !own.isEmpty { found = true }
            let expected = handler(for: source, event: event, executable: executable) as NSDictionary
            if own.count != 1 || own.first.map({ NSDictionary(dictionary: $0) != expected }) ?? true { complete = false }
        }
        return complete ? .installed : found ? .outdated : .notInstalled
    }

    /// Adds Boughmate's hooks to the agent's settings, keeping every other setting and hook.
    /// Earlier Boughmate hooks are replaced, so running it again never duplicates them.
    static func installHooks(for source: NotchNotice.Source, file: URL,
                             executable: String? = Bundle.main.executableURL?.path) throws {
        guard !isTranslocated(executable) else { throw InstallError.translocated }
        var root = try readObject(file) ?? [:]
        var hooks = root["hooks"] as? [String: Any] ?? [:]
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
            groups.append(group(for: source, event: event, executable: executable))
            hooks[event] = groups
        }
        root["hooks"] = hooks
        try write(root, to: file)
    }

    static func statusLineState(file: URL, executable: String? = Bundle.main.executableURL?.path) -> InstallState {
        guard let root = try? readObject(file),
              let current = (root["statusLine"] as? [String: Any])?["command"] as? String,
              let parts = boughmateCommand(current, flag: ClaudeUsage.flag) else { return .notInstalled }
        return parts.executable == (executable ?? installedExecutable) ? .installed : .outdated
    }

    /// The status line Boughmate hands its input on to, when it took the place of one.
    static func chainedStatusLine(file: URL) -> String? {
        guard let root = try? readObject(file),
              let current = (root["statusLine"] as? [String: Any])?["command"] as? String else { return nil }
        return boughmateCommand(current, flag: ClaudeUsage.flag)?.chained
    }

    /// Sets Boughmate as Claude Code's status line. A status line already there keeps running after
    /// Boughmate, and installing again, from this copy or another, never wraps it twice.
    static func installStatusLine(file: URL, executable: String? = Bundle.main.executableURL?.path) throws {
        guard !isTranslocated(executable) else { throw InstallError.translocated }
        var root = try readObject(file) ?? [:]
        var statusLine: [String: Any] = [:]
        var chained: String?
        if let existing = root["statusLine"] {
            guard let object = existing as? [String: Any], let current = object["command"] as? String else {
                throw InstallError.statusLineTaken
            }
            statusLine = object
            if let parts = boughmateCommand(current, flag: ClaudeUsage.flag) {
                chained = parts.chained
            } else if !current.trimmingCharacters(in: .whitespaces).isEmpty {
                chained = current
            }
        }
        statusLine["type"] = "command"
        statusLine["command"] = statusLineCommand(chaining: chained, executable: executable)
        root["statusLine"] = statusLine
        try write(root, to: file)
    }

    /// Puts back the status line Boughmate was handing its input on to, keeping the rest of the setting.
    static func restoreStatusLine(file: URL) throws {
        var root = try readObject(file) ?? [:]
        guard var statusLine = root["statusLine"] as? [String: Any],
              let current = statusLine["command"] as? String,
              let chained = boughmateCommand(current, flag: ClaudeUsage.flag)?.chained else { return }
        statusLine["command"] = chained
        root["statusLine"] = statusLine
        try write(root, to: file)
    }

    /// An unsigned app opened where it was downloaded runs from a temporary copy under
    /// AppTranslocation, which is gone once the app is moved or the Mac restarts.
    static func isTranslocated(_ executable: String?) -> Bool {
        executable?.contains("/AppTranslocation/") == true
    }

    /// Points the hooks and the status line back at this copy when the copy they name no longer
    /// exists, as after the app was moved, and brings this copy's own hooks up to date. A copy that
    /// still exists elsewhere is left alone, so two copies of Boughmate on one Mac never take turns
    /// rewriting the settings. Returns the sources whose hooks were rewritten.
    @discardableResult
    static func repairMovedCommands(enabledSources: [NotchNotice.Source]) -> [NotchNotice.Source] {
        let repaired = enabledSources.filter { repairMovedHooks(for: $0, file: configURL(for: $0)) }
        repairMovedStatusLine(file: configURL(for: .claude))
        return repaired
    }

    /// Whether the agent waits for the notch's answer: every Boughmate approval hook runs in step and
    /// outlasts the wait. An older or hand-written one may run in the background or be cut off early,
    /// and then a card would offer buttons the agent never hears.
    static func waitsForApproval(source: NotchNotice.Source, file: URL) -> Bool {
        guard let hooks = (try? readObject(file))?["hooks"] as? [String: Any] else { return false }
        let approvals = handlers(in: hooks["PermissionRequest"]).filter { handler in
            (handler["command"] as? String).map { isBoughmateCommand($0, flag: source.flag) } == true
        }
        return !approvals.isEmpty && approvals.allSatisfy { handler in
            handler["async"] as? Bool != true &&
                ((handler["timeout"] as? NSNumber)?.doubleValue ?? 600) > AgentApproval.waitLimit(for: source)
        }
    }

    @discardableResult
    static func repairMovedHooks(for source: NotchNotice.Source, file: URL,
                                 executable: String? = Bundle.main.executableURL?.path,
                                 fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> Bool {
        guard !isTranslocated(executable), hookState(for: source, file: file, executable: executable) == .outdated,
              let hooks = (try? readObject(file))?["hooks"] as? [String: Any] else { return false }
        let current = executable ?? installedExecutable
        let named = events(for: source).flatMap { handlers(in: hooks[$0]) }.compactMap { $0["command"] as? String }
            .compactMap { boughmateCommand($0, flag: source.flag)?.executable }
        guard !named.isEmpty, named.allSatisfy({ $0 == current || !fileExists($0) }) else { return false }
        return (try? installHooks(for: source, file: file, executable: executable)) != nil
    }

    @discardableResult
    static func repairMovedStatusLine(file: URL, executable: String? = Bundle.main.executableURL?.path,
                                      fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> Bool {
        guard !isTranslocated(executable), statusLineState(file: file, executable: executable) == .outdated,
              let current = ((try? readObject(file))?["statusLine"] as? [String: Any])?["command"] as? String,
              let named = boughmateCommand(current, flag: ClaudeUsage.flag)?.executable, !fileExists(named)
        else { return false }
        return (try? installStatusLine(file: file, executable: executable)) != nil
    }

    private static func isBoughmateCommand(_ command: String, flag: String) -> Bool {
        boughmateCommand(command, flag: flag) != nil
    }

    /// The executable a Boughmate command runs and, for the status line, the command it hands its
    /// input on to. Only the forms command(_:executable:) and statusLineCommand write are recognised.
    private static func boughmateCommand(_ command: String, flag: String) -> (executable: String, chained: String?)? {
        guard let (executable, rest) = shellWord(command[...]),
              URL(fileURLWithPath: executable).lastPathComponent == "Boughmate" else { return nil }
        if rest == " " + flag { return (executable, nil) }
        let chain = " " + flag + " " + ClaudeUsage.chainFlag + " "
        guard flag == ClaudeUsage.flag, rest.hasPrefix(chain),
              let (chained, end) = shellWord(rest.dropFirst(chain.count)), end.isEmpty else { return nil }
        return (executable, chained)
    }

    /// Reads one shell word written by quoted(_:): single-quoted runs joined by `\'`. Earlier
    /// versions wrote a path without spaces bare, so unquoted characters other than quotes and
    /// backslashes count too; that keeps those hooks from being left behind as duplicates.
    private static func shellWord(_ text: Substring) -> (word: String, rest: Substring)? {
        var word = ""
        var index = text.startIndex
        while index < text.endIndex, text[index] != " " {
            if text[index] == "'" {
                let start = text.index(after: index)
                guard let close = text[start...].firstIndex(of: "'") else { return nil }
                word += text[start..<close]
                index = text.index(after: close)
            } else if text[index...].hasPrefix(#"\'"#) {
                word.append("'")
                index = text.index(index, offsetBy: 2)
            } else if !"\"\\$`;&|<>()*?".contains(text[index]) {
                word.append(text[index])
                index = text.index(after: index)
            } else {
                return nil
            }
        }
        return index == text.startIndex ? nil : (word, text[index...])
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
    /// A linked file, as in a dotfiles folder, is written where the link points, so the link and
    /// the file's permissions stay.
    private static func write(_ object: [String: Any], to file: URL) throws {
        let target = file.resolvingSymlinksInPath()
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            let data = try JSONSerialization.data(withJSONObject: object, options: options)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                let backup = file.appendingPathExtension("boughmate-backup")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try FileManager.default.copyItem(at: target, to: backup)
                }
            }
            try (data + Data("\n".utf8)).write(to: target, options: .atomic)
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
