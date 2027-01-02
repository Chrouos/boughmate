import Foundation

/// A process that listens for connections from a project folder, and who started it.
struct DevServer: Identifiable, Equatable, Sendable {
    /// macOS gives the pid of an ended process to a new one, so a pid names a process only together
    /// with its start time.
    struct ID: Hashable, Sendable {
        let pid: pid_t
        let started: Date
    }

    /// What the agent that started a server is doing.
    enum Activity: Equatable, Sendable {
        /// A turn of its session is under way, also while it waits for approval or for subagents.
        case working
        /// Its last turn ended then.
        case idle(since: Date)
        /// Its process has ended, whatever was last heard of its session.
        case ended
        /// Nothing tells: no mark names its session, or Boughmate has not heard from it.
        case unknown
    }

    enum Owner: Equatable, Sendable {
        case agent(NotchNotice.Source, Activity)
        /// No agent left its marks in the environment, which is all that is known.
        case person
        /// The environment could not be read.
        case unknown
    }

    /// The page's headings, in order.
    enum Group: CaseIterable, Sendable {
        case agent, person, unknown
    }

    let id: ID
    let project: String
    let folder: String
    /// What runs, such as "vite". See `DevServerTool`.
    let tool: String
    /// Sorted, each once.
    let ports: [UInt16]
    /// A scan tells only `ended` from `unknown`. `list` adds what was heard of the session.
    var owner: Owner
    /// The session that started it, as `agentSessions` names it, if its mark says.
    let session: String?

    var group: Group {
        switch owner {
        case .agent: .agent
        case .person: .person
        case .unknown: .unknown
        }
    }

    static func url(port: UInt16) -> URL { URL(string: "http://localhost:\(port)")! }
}

/// Which of the servers that agents started count as forgotten, for the circle left of the collapsed bar.
/// The raw values are saved.
enum DevServerReminder: String, CaseIterable, Sendable {
    case off, ended, idle10, idle30, idle60

    static let standard = Self.idle30

    var title: String {
        switch self {
        case .off: "不顯示"
        case .ended: "Agent 結束後"
        case .idle10: "閒置 10 分鐘"
        case .idle30: "閒置 30 分鐘"
        case .idle60: "閒置 1 小時"
        }
    }

    /// How long an agent may be idle before its servers count, or nil when being idle is no reason.
    private var idleLimit: TimeInterval? {
        switch self {
        case .off, .ended: nil
        case .idle10: 10 * 60
        case .idle30: 30 * 60
        case .idle60: 60 * 60
        }
    }

    func counts(_ server: DevServer, now: Date = .now) -> Bool {
        guard self != .off, case .agent(_, let activity) = server.owner else { return false }
        switch activity {
        case .ended: return true
        case .idle(let since): return idleLimit.map { now.timeIntervalSince(since) >= $0 } ?? false
        case .working, .unknown: return false
        }
    }
}

/// A live process as the kernel describes it.
struct RunningProcess: Equatable, Sendable {
    let id: DevServer.ID
    let parent: pid_t
    /// The file name of its program.
    let name: String

    /// Both the command-line tool and the app's own copy of it, such as "codex-aarch64-apple-darwin".
    var isCodex: Bool {
        let name = name.lowercased()
        return name == "codex" || name.hasPrefix("codex-")
    }
}

/// What a scan reads of a process that listens from a project folder, before anything is concluded.
struct ListeningProcess: Equatable, Sendable {
    let process: RunningProcess
    let folder: String
    let tool: String
    let ports: Set<UInt16>
    /// Nil when the environment could not be read.
    let marks: AgentMarks?
    /// The nearest first.
    let ancestors: [RunningProcess]
}

/// The marks an agent leaves in the environment of what it starts. Everything started from there
/// inherits them, so they outlast the agent and a server that detached from it.
struct AgentMarks: Equatable, Sendable {
    var sources: Set<NotchNotice.Source> = []
    var claudePID: pid_t?
    /// The `session_id` of its hooks. Codex leaves `CODEX_THREAD_ID`, but nothing shows that its hooks use
    /// the same one, so that stays unread.
    var claudeSession: String?

    private static let keys: [String: NotchNotice.Source] = [
        "CLAUDECODE": .claude, "CLAUDE_PID": .claude, "CLAUDE_CODE_SESSION_ID": .claude,
        "CODEX_THREAD_ID": .codex, "CODEX_SESSION_ID": .codex, "CODEX_CI": .codex, "CODEX_SANDBOX": .codex
    ]
    /// The strings macOS puts after the environment, whatever is in it.
    private static let systemKeys: Set = ["pfz", "stack_guard", "malloc_entropy", "ptr_munge", "main_stack", "executable_file"]

    /// Reads what `KERN_PROCARGS2` returns: the number of arguments, the path of the program, its arguments
    /// and its environment, each ended by a zero byte. The environment holds secrets, so the only values ever
    /// turned into text are those of `CLAUDE_PID` and `CLAUDE_CODE_SESSION_ID`.
    ///
    /// The arguments are searched too, not counted off. A server that renames itself, as Next.js does,
    /// writes over them and leaves fewer than the number says, so counting would skip part of the environment.
    ///
    /// Nil when there is no environment to read: macOS withholds that of its own programs, and some
    /// servers, such as Puma, wipe theirs.
    init?(processArguments bytes: [UInt8]) {
        let countSize = MemoryLayout<Int32>.size
        guard bytes.count > countSize else { return nil }
        let argumentCount = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        // An empty value leaves one part, as after `CLAUDECODE= npm run dev`, which takes the mark off.
        let strings = bytes[countSize...].split(separator: 0).dropFirst()
            .map { $0.split(separator: UInt8(ascii: "="), maxSplits: 1) }
            .prefix { !Self.systemKeys.contains(Self.key(of: $0)) }
        guard strings.count > argumentCount else { return nil }
        for string in strings where string.count == 2 {
            let key = Self.key(of: string)
            guard let source = Self.keys[key] else { continue }
            sources.insert(source)
            switch key {
            case "CLAUDE_PID": claudePID = pid_t(String(decoding: string[1], as: UTF8.self))
            // No hook names a longer one.
            case "CLAUDE_CODE_SESSION_ID" where string[1].count <= 256: claudeSession = String(decoding: string[1], as: UTF8.self)
            default: break
            }
        }
    }

    private static func key(of string: [ArraySlice<UInt8>]) -> String {
        string.first.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    init(sources: Set<NotchNotice.Source> = [], claudePID: pid_t? = nil, claudeSession: String? = nil) {
        self.sources = sources
        self.claudePID = claudePID
        self.claudeSession = claudeSession
    }
}

extension DevServer {
    /// Apps keep their own servers in `~/Library` or run from `/`, so a server counts as someone's work
    /// only when it runs in a folder inside the home folder.
    static func isProjectFolder(_ folder: String, home: String) -> Bool {
        let library = home + "/Library"
        return folder.hasPrefix(home + "/") && folder != library && !folder.hasPrefix(library + "/")
    }

    static func servers(among found: [ListeningProcess], process: (pid_t) -> RunningProcess?) -> [DevServer] {
        let ports = Dictionary(found.map { ($0.process.id, $0.ports) }, uniquingKeysWith: { first, _ in first })
        return found
            // A reloader and its worker, as in Flask and Uvicorn, listen on one socket. Stopping the first
            // ends both, while the worker would only be started again.
            .filter { server in !server.ancestors.contains { ports[$0.id]?.isSuperset(of: server.ports) == true } }
            .map { server in
                let owner = owner(of: server, process: process)
                // The marks name a session of Claude Code, which is not the one behind a server that Codex started.
                let session: String? = if case .agent(.claude, _) = owner { server.marks?.claudeSession } else { nil }
                return DevServer(id: server.process.id,
                                 project: NotchNotice.projectName(fromWorkingDirectory: server.folder) ?? server.folder,
                                 folder: server.folder, tool: server.tool, ports: server.ports.sorted(), owner: owner,
                                 session: session.map { NotchNotice.Source.claude.rawValue + ":" + $0 })
            }
    }

    /// The page's list: those whose agent has ended, then those whose agent is idle, each the newest first.
    static func list(_ found: [DevServer], turns: AgentTurns) -> [DevServer] {
        found.map { server in
            guard case .agent(let source, .unknown) = server.owner, let activity = server.session.flatMap({ turns[$0] }) else { return server }
            var server = server
            server.owner = .agent(source, activity)
            return server
        }
        .sorted { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.id.started != rhs.id.started ? lhs.id.started > rhs.id.started : lhs.id.pid > rhs.id.pid
        }
    }

    private var rank: Int {
        switch owner {
        case .agent(_, .ended): 0
        case .agent(_, .idle): 1
        default: 2
        }
    }

    /// One agent can run another, and a server then has the marks of both. The nearest of them among its
    /// ancestors started it. Once it is detached from both, Claude Code is named, since only its mark says
    /// which process it was.
    static func owner(of server: ListeningProcess, process: (pid_t) -> RunningProcess?) -> Owner {
        guard let marks = server.marks else { return .unknown }
        // A process with that pid that began after the server is another one, which got the pid later.
        let claude = marks.claudePID.flatMap(process).flatMap { $0.id.started <= server.process.id.started ? $0 : nil }
        let nearest = server.ancestors.lazy.compactMap { ancestor -> NotchNotice.Source? in
            if marks.sources.contains(.codex), ancestor.isCodex { return .codex }
            return claude?.id == ancestor.id ? .claude : nil
        }.first
        switch nearest ?? (marks.sources.contains(.claude) ? .claude : marks.sources.first) {
        case .claude: return .agent(.claude, marks.claudePID != nil && claude == nil ? .ended : .unknown)
        // Codex leaves no pid behind, so nothing shows that it has ended.
        case .codex: return .agent(.codex, .unknown)
        case nil: return .person
        }
    }

    /// The servers under each heading, without the empty ones.
    static func grouped(_ servers: [DevServer]) -> [(group: Group, servers: [DevServer])] {
        Group.allCases.compactMap { group in
            let members = servers.filter { $0.group == group }
            return members.isEmpty ? nil : (group, members)
        }
    }
}
