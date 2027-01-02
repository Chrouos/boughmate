import Foundation

/// Dev servers: which processes count as one, and who is said to have started them.
@main
enum DevServersCheck {
    static func main() {
        marks()
        owners()
        listing()
        print("Dev server checks passed")
    }

    // MARK: Environment

    /// What the kernel hands over: the count, the program, zeros up to a whole word, then every string.
    private static func bytes(_ count: Int32, _ strings: [String], zeros: Int = 0, then rest: [String] = []) -> [UInt8] {
        var bytes = withUnsafeBytes(of: count) { Array($0) }
        for text in ["/opt/homebrew/bin/node", "", ""] + strings { bytes += Array(text.utf8) + [0] }
        bytes += Array(repeating: 0, count: zeros)
        for text in rest { bytes += Array(text.utf8) + [0] }
        return bytes
    }

    private static func marks() {
        let system = ["ptr_munge=", "main_stack=", "executable_file=0x1,0x2"]
        func read(_ environment: [String]) -> AgentMarks? {
            AgentMarks(processArguments: bytes(2, ["node", "server.js"] + environment, zeros: 40, then: system))
        }
        precondition(read(["PATH=/bin", "CLAUDECODE=1", "CLAUDE_PID=4242", "HOME=/Users/me"]) ==
                     AgentMarks(sources: [.claude], claudePID: 4242))
        for key in ["CODEX_THREAD_ID", "CODEX_SESSION_ID", "CODEX_CI", "CODEX_SANDBOX"] {
            precondition(read(["PATH=/bin", key + "=x"]) == AgentMarks(sources: [.codex]), "\(key) is a mark of Codex")
        }
        precondition(read(["CLAUDECODE=1", "CODEX_CI=1"])?.sources == [.claude, .codex])
        precondition(read(["PATH=/bin", "CLAUDE_CODE_USE_BEDROCK=1", "CODEX_HOME=/a", "MY_CLAUDECODE=1", "NOTE=CLAUDECODE=1"]) == AgentMarks(),
                     "settings of a person's own shell are no marks")
        precondition(read(["PATH=/bin", "CLAUDECODE=", "CODEX_CI="]) == AgentMarks(), "an emptied mark is taken off")

        // Next.js renames its process, which wipes the arguments and leaves fewer than the count says.
        let renamed = bytes(3, ["next-server (v15.1.0)"], zeros: 30, then: ["CLAUDECODE=1", "CLAUDE_PID=7", "PATH=/bin"] + system)
        precondition(AgentMarks(processArguments: renamed) == AgentMarks(sources: [.claude], claudePID: 7))
        let cutShort = bytes(2, ["next-serv", "CLAUDE_PID=7", "PATH=/bin"], then: system)
        precondition(AgentMarks(processArguments: cutShort)?.claudePID == 7, "the first variable is not taken for an argument")

        precondition(AgentMarks(processArguments: bytes(2, ["ruby", "app.rb"])) == nil, "macOS withheld the environment")
        precondition(AgentMarks(processArguments: bytes(3, ["puma 6.0 [api]"], zeros: 3_000, then: system)) == nil,
                     "a server that wiped its environment tells nothing")
        precondition(AgentMarks(processArguments: []) == nil && AgentMarks(processArguments: [1, 0, 0, 0]) == nil)
    }

    // MARK: Who started it

    private static let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private static func running(_ pid: pid_t, _ name: String, at minutes: Double, parent: pid_t = 1) -> RunningProcess {
        RunningProcess(id: .init(pid: pid, started: noon + minutes * 60), parent: parent, name: name)
    }

    private static func listening(_ process: RunningProcess, in folder: String = "/Users/me/website", ports: Set<UInt16> = [3000],
                                  marks: AgentMarks? = AgentMarks(), under ancestors: [RunningProcess] = []) -> ListeningProcess {
        ListeningProcess(process: process, folder: folder, ports: ports, marks: marks, ancestors: ancestors)
    }

    private static func owners() {
        let claude = running(50, "2.1.3", at: 0), codex = running(60, "codex", at: 1), shell = running(70, "zsh", at: 2)
        let node = running(100, "node", at: 10)
        func owner(_ marks: AgentMarks?, under ancestors: [RunningProcess] = [], alive: [RunningProcess] = []) -> DevServer.Owner {
            DevServer.owner(of: listening(node, marks: marks, under: ancestors)) { pid in alive.first { $0.id.pid == pid } }
        }
        let byClaude = AgentMarks(sources: [.claude], claudePID: 50), byCodex = AgentMarks(sources: [.codex])
        let byBoth = AgentMarks(sources: [.claude, .codex], claudePID: 50)

        precondition(owner(AgentMarks()) == .person)
        precondition(owner(nil) == .unknown, "an environment that cannot be read does not make it the person's")
        precondition(owner(byClaude, alive: [claude]) == .agent(.claude, .running), "a detached server keeps its agent")
        precondition(owner(byClaude) == .agent(.claude, .gone))
        precondition(owner(byClaude, alive: [running(50, "Safari", at: 11)]) == .agent(.claude, .gone),
                     "a process that got the pid after the server began is not its agent")
        precondition(owner(byClaude, alive: [running(50, "2.1.3", at: 10)]) == .agent(.claude, .running))
        precondition(owner(AgentMarks(sources: [.claude])) == .agent(.claude, .unknown), "without a pid nothing says it is gone")

        precondition(owner(byCodex, under: [shell, codex], alive: [codex]) == .agent(.codex, .running))
        precondition(owner(byCodex, under: [running(61, "codex-aarch64-apple-darwin", at: 0)]) == .agent(.codex, .running))
        precondition(owner(byCodex, under: [shell]) == .agent(.codex, .unknown), "Codex is never said to be gone")

        precondition(owner(byBoth, under: [shell, codex, claude], alive: [claude]) == .agent(.codex, .running),
                     "Codex run by Claude Code started it")
        precondition(owner(byBoth, under: [shell, claude, codex], alive: [claude]) == .agent(.claude, .running),
                     "Claude Code run by Codex started it")
        precondition(owner(byBoth, under: [shell, codex]) == .agent(.codex, .running))
        precondition(owner(byBoth, alive: [claude]) == .agent(.claude, .running), "detached from both, the one with a pid is named")
        precondition(owner(byBoth) == .agent(.claude, .gone))
    }

    // MARK: The list

    private static func listing() {
        let home = "/Users/me"
        for folder in ["/Users/me/website", "/Users/me/Documents/api/server", "/Users/me/Library-tools"] {
            precondition(DevServer.isProjectFolder(folder, home: home), folder)
        }
        for folder in ["/", "/Users/me", "/Users/me/Library", "/Users/me/Library/Application Support/Steam", "/Users/meg/site", "/opt/site"] {
            precondition(!DevServer.isProjectFolder(folder, home: home), folder)
        }

        let claude = running(50, "2.1.3", at: 0)
        let gone = AgentMarks(sources: [.claude], claudePID: 51), there = AgentMarks(sources: [.claude], claudePID: 50)
        let list = DevServer.list([
            listening(running(1, "node", at: 9), in: "/Users/me/mine"),
            listening(running(2, "node", at: 1), in: "/Users/me/forgotten-old", marks: gone),
            listening(running(3, "bun", at: 8), in: "/Users/me/busy", ports: [5173, 24678, 3000], marks: there),
            listening(running(4, "ruby", at: 9), in: "/Users/me/rails", marks: nil),
            listening(running(5, "node", at: 5), in: "/Users/me/forgotten", marks: gone)
        ]) { $0 == 50 ? claude : nil }
        let groups = DevServer.grouped(list)
        precondition(groups.map(\.group) == [.agent, .person, .unknown])
        precondition(groups.map { $0.servers.map(\.project) } == [["forgotten", "forgotten-old", "busy"], ["mine"], ["rails"]],
                     "those whose agent is gone come first, then the newest")
        let busy = list.first { $0.project == "busy" }!
        precondition(busy.ports == [3000, 5173, 24678] && busy.program == "bun" && busy.folder == "/Users/me/busy")
        precondition(DevServer.grouped(list.filter { $0.group == .person }).count == 1 && DevServer.grouped([]).isEmpty)
        precondition(DevServer.url(port: 5173).absoluteString == "http://localhost:5173")

        // A reloader shares its socket with the worker it starts.
        let reloader = running(20, "python3.13", at: 1), worker = running(21, "python3.13", at: 2, parent: 20)
        func projects(workerPorts: Set<UInt16>) -> [pid_t] {
            DevServer.list([listening(worker, ports: workerPorts, under: [reloader]), listening(reloader, ports: [8000])]) { _ in nil }.map(\.id.pid)
        }
        precondition(projects(workerPorts: [8000]) == [20], "the worker is not listed beside its reloader")
        precondition(projects(workerPorts: [8000, 9229]) == [21, 20], "a child with a port of its own is")
    }
}
