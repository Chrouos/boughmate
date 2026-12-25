import Foundation

/// What an agent is doing, in a verb and the few words that name its object: a file's name, a
/// program's name, a site. Never file contents, whole commands or full paths.
struct AgentActivity: Equatable {
    enum Kind: String {
        case read, edit, search, run, web, delegate, message, tool

        /// The line on the agents page, before translation; `%@` is the object.
        var format: String {
            switch self {
            case .read: "讀取 %@"
            case .edit: "修改 %@"
            case .search: "搜尋 %@"
            case .run: "執行 %@"
            case .web: "查詢 %@"
            case .delegate: "派出 %@"
            case .message: "傳訊息給 %@"
            case .tool: "使用 %@"
            }
        }

        var icon: String {
            switch self {
            case .read: "doc.text"
            case .edit: "pencil"
            case .search: "magnifyingglass"
            case .run: "terminal"
            case .web: "globe"
            case .delegate: "person.2"
            case .message: "paperplane"
            case .tool: "wrench.and.screwdriver"
            }
        }
    }

    let kind: Kind
    let object: String
    static let objectLimit = 80

    init?(kind: Kind, object: String) {
        let line = object.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        self.kind = kind
        self.object = String(trimmed.prefix(Self.objectLimit))
    }

    /// The agents' own bookkeeping, which says nothing about the work.
    private static let quietTools: Set<String> = ["TodoWrite", "TaskCreate", "TaskUpdate", "TaskList", "TaskGet",
                                                  "ToolSearch", "update_plan"]

    init?(tool: String, input: [String: Any]) {
        guard !tool.isEmpty, !Self.quietTools.contains(tool) else { return nil }
        func text(_ key: String) -> String { input[key] as? String ?? "" }
        func fileName(_ path: String) -> String { path.isEmpty ? "" : (path as NSString).lastPathComponent }
        let kind: Kind, object: String
        switch tool {
        case "Read":
            (kind, object) = (.read, fileName(text("file_path")))
        case "Edit", "MultiEdit", "Write", "NotebookEdit":
            (kind, object) = (.edit, fileName(text("file_path").isEmpty ? text("notebook_path") : text("file_path")))
        case "apply_patch":
            let files = AgentApproval.patchedFiles(text("command").isEmpty ? text("patch") : text("command"))
            (kind, object) = (.edit, fileName(files.first ?? ""))
        case "Grep", "Glob":
            (kind, object) = (.search, text("pattern"))
        case "Bash":
            (kind, object) = (.run, Self.programName(text("command")))
        case "WebFetch":
            (kind, object) = (.web, URL(string: text("url"))?.host() ?? "")
        case "WebSearch":
            (kind, object) = (.web, text("query"))
        case "Agent", "Task":
            (kind, object) = (.delegate, text("subagent_type").isEmpty ? text("description") : text("subagent_type"))
        case "SendMessage":
            // Only who it goes to, never what it says.
            (kind, object) = (.message, text("to"))
        default:
            (kind, object) = (.tool, "")
        }
        // Work is under way also when what it is about cannot be named, or is better left out.
        let isNamed = !object.allSatisfy(\.isWhitespace)
        self.init(kind: kind, object: isNamed ? object : AgentApproval.displayName(tool))
    }

    /// "npm test" from `cd web && CI=1 npm test --token …`: the program and, when it is a plain
    /// word, its subcommand. Arguments and variables stay out, since they can hold secrets.
    static func programName(_ command: String) -> String {
        // A line that only changes folder, sets a variable or remarks on the next one says nothing yet.
        let steps = command.replacingOccurrences(of: "\\\n", with: "").replacingOccurrences(of: "\t", with: " ").split(whereSeparator: \.isNewline).flatMap { line in
            (" " + line).components(separatedBy: " #")[0].replacingOccurrences(of: "&&", with: ";").split(separator: ";")
        }
        var changesFolder = false
        for step in steps {
            let parts = step.split(separator: " ")
            let words = parts.drop { $0.contains("=") }
            // A quoted or computed value, or a list, may go on past its first space, and its next word is not a program.
            guard !parts.prefix(parts.count - words.count).contains(where: { $0.contains { "\"'`$\\(".contains($0) } })
            else { return "" }
            guard let program = words.first else { continue }
            // Its path may go on past a space, and then this is only a piece of a folder's name.
            guard !program.contains("\""), !program.contains("'") else { return "" }
            if program == "cd" {
                // The rest of a quoted folder is not a program either.
                guard ["\"", "'"].allSatisfy({ step.components(separatedBy: $0).count % 2 == 1 }) else { return "" }
                changesFolder = true
                continue
            }
            let name = (String(program) as NSString).lastPathComponent
            guard isPlainWord(name) else { return "" }
            let takesSubcommand: Set<String> = ["npm", "pnpm", "yarn", "bun", "git", "gh", "cargo", "go", "swift", "docker",
                                                "kubectl", "make", "brew", "pip", "uv", "xcodebuild", "terraform", "dotnet"]
            if takesSubcommand.contains(name), let next = words.dropFirst().first, isPlainWord(String(next)) {
                return name + " " + next
            }
            return name
        }
        return changesFolder ? "cd" : ""
    }

    private static func isPlainWord(_ word: String) -> Bool {
        guard let first = word.unicodeScalars.first, CharacterSet.alphanumerics.contains(first), word.count <= 40 else { return false }
        return word.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._-:+".unicodeScalars.contains($0)) }
    }
}

/// A subagent at work for a session.
struct AgentHelper: Equatable, Identifiable {
    let id: String
    /// "Explore" or "reviewer", when the agent named it.
    var name: String?
    var activity: AgentActivity?
}

/// A step inside a turn: a tool about to run, calls that got their results, or a subagent coming or going. Unlike the events
/// that make notices, which any process on this Mac can hear, these go over the socket only the
/// user can open, since they name files and programs.
struct AgentReport: Equatable {
    enum Step: Equatable {
        case using(AgentActivity, helper: String?)
        case helperStarted(id: String, name: String?)
        case helperStopped(id: String)
        /// Calls that may have waited for approval have their results: Claude Code's whole batch
        /// from one agent, or the one Codex call named by `AgentApproval.callID`.
        case resolved(helper: String?, call: String?)
    }

    /// "source:session", the key of the session it belongs to.
    let session: String
    let step: Step
    /// The turn an agent's own step belongs to.
    let turn: String?

    init(session: String, step: Step, turn: String? = nil) {
        self.session = session
        self.step = step
        self.turn = turn
    }

    private static func identifier(_ value: Any?) -> String? {
        guard let value = value as? String, !value.isEmpty, value.utf8.count <= 256 else { return nil }
        return value
    }

    /// Read from a hook's input; nil for any other event and for tools not worth showing.
    init?(source: NotchNotice.Source, input: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              let session = Self.identifier(object["session_id"]) else { return nil }
        let helper = Self.identifier(object["agent_id"])
        switch object["hook_event_name"] as? String {
        case "PreToolUse":
            guard let tool = Self.identifier(object["tool_name"]),
                  let activity = AgentActivity(tool: tool, input: object["tool_input"] as? [String: Any] ?? [:])
            else { return nil }
            step = .using(activity, helper: helper)
        case "SubagentStart":
            guard let helper else { return nil }
            step = .helperStarted(id: helper, name: Self.name(object["agent_type"]))
        case "SubagentStop":
            guard let helper else { return nil }
            step = .helperStopped(id: helper)
        case "PostToolBatch":
            step = .resolved(helper: helper, call: nil)
        case "PostToolUse":
            guard let tool = Self.identifier(object["tool_name"]) else { return nil }
            step = .resolved(helper: helper, call: AgentApproval.callID(tool: tool, input: object["tool_input"] as? [String: Any] ?? [:]))
        default: return nil
        }
        self.session = source.rawValue + ":" + session
        turn = helper == nil ? Self.identifier(object["turn_id"]) ?? Self.identifier(object["prompt_id"]) : nil
    }

    private static func name(_ value: Any?) -> String? {
        identifier(value).map { String($0.prefix(AgentActivity.objectLimit)) }
    }

    // MARK: On the socket

    static let messageKey = "report"

    var message: [String: Any] {
        var fields = ["session": session]
        fields["turn"] = turn
        switch step {
        case .using(let activity, let helper):
            fields["activity"] = activity.kind.rawValue
            fields["object"] = activity.object
            fields["helper"] = helper
        case .helperStarted(let id, let name):
            fields["started"] = id
            fields["name"] = name
        case .helperStopped(let id):
            fields["stopped"] = id
        case .resolved(let helper, let call):
            fields["resolved"] = call ?? ""
            fields["helper"] = helper
        }
        return [Self.messageKey: fields]
    }

    init?(message: [String: Any]) {
        guard let fields = message[Self.messageKey] as? [String: String],
              let session = Self.identifier(fields["session"]) else { return nil }
        self.session = session
        turn = Self.identifier(fields["turn"])
        if let kind = fields["activity"].flatMap(AgentActivity.Kind.init(rawValue:)),
           let activity = AgentActivity(kind: kind, object: fields["object"] ?? "") {
            step = .using(activity, helper: Self.identifier(fields["helper"]))
        } else if let id = Self.identifier(fields["started"]) {
            step = .helperStarted(id: id, name: Self.name(fields["name"]))
        } else if let id = Self.identifier(fields["stopped"]) {
            step = .helperStopped(id: id)
        } else if let call = fields["resolved"], call.utf8.count <= 256 {
            step = .resolved(helper: Self.identifier(fields["helper"]), call: call.isEmpty ? nil : call)
        } else {
            return nil
        }
    }

    /// Runs inside the hook process. With the app closed there is nobody to tell.
    func send(socketPath: String = AgentApproval.socketPath) {
        guard var socket = HookSocket(path: socketPath) else { return }
        _ = socket.send(message)
        socket.close()
    }
}
