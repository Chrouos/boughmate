import AppKit

/// The dev servers page: which processes it lists and who it says started them, when it scans, and how
/// it stops a server. The last part runs servers of its own and never signals any other process.
@main
enum DevServersCheck {
    @MainActor
    static func main() async throws {
        if let index = CommandLine.arguments.firstIndex(of: "--serve") {
            serve(ports: Int(CommandLine.arguments[index + 1])!, ignoresStop: CommandLine.arguments.contains("--stubborn"))
        }
        marks()
        tools()
        owners()
        listing()
        turns()
        sessions()
        sizes()
        reminder()
        try await scanning()
        try await circle()
        await pageAndPanel()
        await circleAndPanel()
        try await realServers()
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
        precondition(read(["CLAUDE_CODE_SESSION_ID=5f0c-a1", "CLAUDE_PID=7"]) == AgentMarks(sources: [.claude], claudePID: 7, claudeSession: "5f0c-a1"))
        precondition(read(["CLAUDE_CODE_SESSION_ID=" + String(repeating: "a", count: 257)])?.claudeSession == nil)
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

    // MARK: What runs

    private static func tools() {
        func tool(_ arguments: String..., program: String = "node") -> String {
            DevServerTool.name(program: program, processArguments: bytes(Int32(arguments.count), arguments, then: ["PATH=/bin", "API_TOKEN=secret"]))
        }
        for (expected, arguments) in [
            ("vite", ["node", "/Users/me/site/node_modules/.bin/vite", "--port", "3000"]),
            ("vite", ["/opt/homebrew/bin/node", "node_modules/vite/bin/vite.js"]),
            ("storybook", ["node", "--enable-source-maps", "--require", "./trace.js", "node_modules/.bin/storybook", "dev", "-p", "6006"]),
            ("api.ts", ["node", "--watch", "api.ts"]),
            // Titles that took the place of the arguments.
            ("next-server", ["next-server (v15.1.0)", "", ""]),
            ("next-serv", ["next-serv"])
        ] {
            let bytes = bytes(Int32(arguments.count), arguments, then: ["PATH=/bin"])
            precondition(DevServerTool.name(program: "node", processArguments: bytes) == expected, "\(arguments) is \(expected)")
        }
        for program in ["Python", "python3.13"] {
            precondition(tool(program, "-m", "http.server", "8000", program: program) == "http.server")
            precondition(tool(program, "-u", "-X", "dev", "/x/.venv/bin/uvicorn", "main:app", program: program) == "uvicorn")
            precondition(tool(program, "manage.py", "runserver", program: program) == "manage.py")
        }
        precondition(tool("ruby", "-rbundler/setup", "bin/rails", "server", program: "ruby") == "rails")
        precondition(tool("puma 6.0 (tcp://localhost:3000) [shop]", "", program: "ruby") == "puma")
        precondition(tool("bun", "run", "--hot", "src/api.ts", program: "bun") == "api.ts")
        precondition(tool("hugo", "server", program: "hugo") == "hugo", "a tool that is its own program keeps its name")

        for arguments in [["node", "index.js"], ["node", "dist/server.js"], ["node", "."], ["node"], [], ["node", "-e", "serve()"], ["node", "-pe", "x/y"],
                          ["node", "--eval", "fetch/secret"], ["node", "--print", "fetch/secret"]] {
            let bytes = bytes(Int32(arguments.count), arguments, then: ["PATH=/bin"])
            precondition(DevServerTool.name(program: "node", processArguments: bytes) == "node", "\(arguments) says no more than node")
        }
        precondition(tool("python3", "main.py", program: "python3.13") == "python3.13")
        precondition(tool("python3", "-c", "import/secret", program: "python3.13") == "python3.13")

        // None of these is the script, so none may show: a value of an option not known here, and the
        // environment, which begins early when an argument is empty or a title filled all of them.
        precondition(tool("node", "--access-key", "sk-secret", "api.js") == "node")
        precondition(tool("node", "") == "node")
        precondition(DevServerTool.name(program: "node", processArguments: bytes(2, ["node", "API_TOKEN=a/secret"])) == "node")
        precondition(DevServerTool.name(program: "node", processArguments: bytes(2, ["next-serv", "API_TOKEN=a/secret"])) == "next-serv")
        precondition(DevServerTool.name(program: "node", processArguments: []) == "node", "the kernel said nothing")
    }

    // MARK: Who started it

    private static let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private static func running(_ pid: pid_t, _ name: String, at minutes: Double, parent: pid_t = 1) -> RunningProcess {
        RunningProcess(id: .init(pid: pid, started: noon + minutes * 60), parent: parent, name: name)
    }

    private static func listening(_ process: RunningProcess, in folder: String = "/Users/me/website", ports: Set<UInt16> = [3000],
                                  marks: AgentMarks? = AgentMarks(), under ancestors: [RunningProcess] = []) -> ListeningProcess {
        ListeningProcess(process: process, folder: folder, tool: process.name, ports: ports, marks: marks, ancestors: ancestors)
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
        precondition(owner(byClaude, alive: [claude]) == .agent(.claude, .unknown), "a process that runs does not say what its agent does")
        precondition(owner(byClaude) == .agent(.claude, .ended), "a detached server keeps its agent")
        precondition(owner(byClaude, alive: [running(50, "Safari", at: 11)]) == .agent(.claude, .ended),
                     "a process that got the pid after the server began is not its agent")
        precondition(owner(byClaude, alive: [running(50, "2.1.3", at: 10)]) == .agent(.claude, .unknown))
        precondition(owner(AgentMarks(sources: [.claude])) == .agent(.claude, .unknown), "without a pid nothing says it has ended")

        precondition(owner(byCodex, under: [shell, codex], alive: [codex]) == .agent(.codex, .unknown))
        precondition(owner(byCodex, under: [shell]) == .agent(.codex, .unknown), "Codex is never said to have ended")

        precondition(owner(byBoth, under: [shell, codex, claude], alive: [claude]) == .agent(.codex, .unknown),
                     "Codex run by Claude Code started it")
        precondition(owner(byBoth, under: [running(61, "codex-aarch64-apple-darwin", at: 0)]) == .agent(.codex, .unknown))
        precondition(owner(byBoth, under: [shell, claude, codex], alive: [claude]) == .agent(.claude, .unknown),
                     "Claude Code run by Codex started it")
        precondition(owner(byBoth, alive: [claude]) == .agent(.claude, .unknown), "detached from both, the one with a pid is named")
        precondition(owner(byBoth) == .agent(.claude, .ended))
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
        let gone = AgentMarks(sources: [.claude], claudePID: 51, claudeSession: "gone")
        func there(_ session: String) -> AgentMarks { AgentMarks(sources: [.claude], claudePID: 50, claudeSession: session) }
        // Codex, run by a Claude Code that is idle.
        let codex = AgentMarks(sources: [.claude, .codex], claudePID: 50, claudeSession: "idle")
        var turns = AgentTurns()
        turns.setWorking(["claude:busy"])
        for session in ["claude:idle", "claude:gone"] { turns.end(session, closes: false, at: noon, keeping: []) }
        let list = DevServer.list(DevServer.servers(among: [
            listening(running(1, "node", at: 9), in: "/Users/me/mine"),
            listening(running(2, "node", at: 1), in: "/Users/me/forgotten-old", marks: gone),
            listening(running(3, "bun", at: 8), in: "/Users/me/busy", ports: [5173, 24678, 3000], marks: there("busy")),
            listening(running(6, "node", at: 2), in: "/Users/me/waiting", marks: there("idle")),
            listening(running(7, "node", at: 3), in: "/Users/me/unheard", marks: there("other")),
            listening(running(8, "node", at: 4), in: "/Users/me/by-codex", marks: codex, under: [running(60, "codex", at: 1)]),
            listening(running(4, "ruby", at: 9), in: "/Users/me/rails", marks: nil),
            listening(running(5, "node", at: 5), in: "/Users/me/forgotten", marks: gone)
        ]) { $0 == 50 ? claude : nil }, turns: turns)
        let groups = DevServer.grouped(list)
        precondition(groups.map(\.group) == [.agent, .person, .unknown])
        precondition(groups.map { $0.servers.map(\.project) } == 
                     [["forgotten", "forgotten-old", "waiting", "busy", "by-codex", "unheard"], ["mine"], ["rails"]],
                     "those whose agent has ended come first, then those of an idle one, each the newest first")
        func owner(_ project: String) -> DevServer.Owner? { list.first { $0.project == project }?.owner }
        precondition(owner("busy") == .agent(.claude, .working) && owner("waiting") == .agent(.claude, .idle(since: noon)))
        precondition(owner("unheard") == .agent(.claude, .unknown), "an agent nobody heard from is not called idle")
        precondition(owner("forgotten") == .agent(.claude, .ended), "a process that has ended counts more than its last turn")
        precondition(owner("by-codex") == .agent(.codex, .unknown), "the session of Claude Code says nothing about Codex")
        let busy = list.first { $0.project == "busy" }!
        precondition(busy.ports == [3000, 5173, 24678] && busy.tool == "bun" && busy.folder == "/Users/me/busy")
        precondition(DevServer.grouped(list.filter { $0.group == .person }).count == 1 && DevServer.grouped([]).isEmpty)
        precondition(DevServer.url(port: 5173).absoluteString == "http://localhost:5173")

        // A reloader shares its socket with the worker it starts.
        let reloader = running(20, "python3.13", at: 1), worker = running(21, "python3.13", at: 2, parent: 20)
        func projects(workerPorts: Set<UInt16>) -> [pid_t] {
            DevServer.servers(among: [listening(worker, ports: workerPorts, under: [reloader]), listening(reloader, ports: [8000])]) { _ in nil }.map(\.id.pid)
        }
        precondition(projects(workerPorts: [8000]) == [20], "the worker is not listed beside its reloader")
        precondition(projects(workerPorts: [8000, 9229]) == [21, 20], "a child with a port of its own is")
    }

    // MARK: What its agent does

    private static func turns() {
        var turns = AgentTurns()
        func activity(_ session: String = "claude:a") -> DevServer.Activity? { turns[session] }
        precondition(activity() == nil)
        turns.setWorking(["claude:a", "claude:b"])
        precondition(activity() == .working)
        turns.setWorking(["claude:b"])
        precondition(activity() == nil, "a turn nobody heard the end of says nothing")
        turns.end("claude:a", closes: false, at: noon, keeping: [])
        turns.setWorking([])
        precondition(activity() == .idle(since: noon))
        turns.end("claude:a", closes: true, at: noon + 60, keeping: [])
        precondition(activity() == .idle(since: noon), "closing a session does not make it less idle")
        turns.end("claude:a", closes: false, at: noon + 90, keeping: [])
        precondition(activity() == .idle(since: noon + 90))
        turns.setWorking(["claude:a"])
        turns.setWorking([])
        precondition(activity() == nil, "an earlier end does not come back for a turn that went quiet")

        turns.end("claude:old", closes: false, at: noon, keeping: [])
        turns.end("claude:listed", closes: false, at: noon, keeping: [])
        for index in 0..<2 * AgentTurns.limit {
            turns.end("claude:\(index)", closes: false, at: noon + Double(index + 1), keeping: ["claude:listed"])
        }
        precondition(activity("claude:old") == nil && activity("claude:listed") == .idle(since: noon),
                     "the longest idle are forgotten first, but not one with a server")
        let known = (0..<2 * AgentTurns.limit).filter { activity("claude:\($0)") != nil }
        precondition(known.count == AgentTurns.limit - 1 && known.last == 2 * AgentTurns.limit - 1, "and no more are kept than that")
    }

    /// What the hooks report reaches the page.
    @MainActor
    private static func sessions() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.approvalHookWaits = { _ in true }
        func hook(_ kind: String, _ more: [String: String] = [:]) {
            controller.handleAgentEvent(["kind": kind, "source": "claude", "session": "a"].merging(more) { _, new in new })
        }
        func step(_ step: AgentReport.Step) { controller.receiveReport(AgentReport(session: "claude:a", step: step)) }
        var activity: DevServer.Activity? { controller.devServers.turns["claude:a"] }
        func isIdle() -> Bool {
            if case .idle(let since) = activity { abs(since.timeIntervalSinceNow) < 5 } else { false }
        }
        precondition(activity == nil)
        for end in ["Stop", "Interrupt", "StopFailure", "SessionEnd"] {
            hook("UserPromptSubmit")
            precondition(activity == .working, "a prompt begins a turn")
            hook(end)
            precondition(isIdle(), "\(end) ends it")
        }
        hook("UserPromptSubmit")
        hook("PermissionRequest")
        precondition(activity == .working, "an agent that waits for approval is at work")
        hook("Stop", ["helpers": "h1"])
        precondition(activity == .working, "so is one that waits for its subagents")
        step(.helperStopped(id: "h1"))
        hook("Stop")
        precondition(isIdle())
        // A subagent that outlived the turn asks, and is done.
        hook("PermissionRequest", ["agent": "h2"])
        precondition(activity == .working)
        step(.helperStopped(id: "h2"))
        precondition(isIdle(), "once it is back nobody works")

        hook("UserPromptSubmit")
        controller.expireAgentSessions(now: .distantFuture)
        precondition(activity == nil, "a session that went quiet is not called idle")
        hook("PermissionRequest", ["agent": "h3"])
        step(.helperStopped(id: "h3"))
        precondition(activity == nil, "a subagent does not tell whether the turn of its agent goes on")
        hook("Stop")
        precondition(isIdle(), "an end counts also when its beginning was missed")
    }

    // MARK: Which count as forgotten

    private static func reminder() {
        precondition(DevServerReminder(rawValue: DevServerReminder.standard.rawValue) == .idle30)
        func idle(_ minutes: Double) -> DevServer.Activity { .idle(since: noon - minutes * 60) }
        let limits: [(DevServerReminder, Double)] = [(.idle10, 10), (.idle30, 30), (.idle60, 60)]
        for reminder in DevServerReminder.allCases {
            func counts(_ owner: DevServer.Owner) -> Bool { reminder.counts(server(1, owner: owner), now: noon) }
            precondition(counts(.agent(.claude, .ended)) == (reminder != .off), "\(reminder)")
            for owner in [.agent(.claude, .working), .agent(.claude, .unknown), .agent(.codex, .unknown), .person, .unknown] as [DevServer.Owner] {
                precondition(!counts(owner), "\(owner) never counts, with \(reminder)")
            }
            let limit = limits.first { $0.0 == reminder }?.1
            precondition(counts(.agent(.claude, idle(7 * 24 * 60))) == (limit != nil), "\(reminder)")
            if let limit {
                precondition(counts(.agent(.claude, idle(limit))) && !counts(.agent(.claude, idle(limit - 0.1))), "\(reminder) begins on time")
            }
        }
    }

    private static func server(_ pid: pid_t, ports: [UInt16] = [3000], owner: DevServer.Owner = .person, session: String? = nil) -> DevServer {
        // No process has a pid this high, so nothing the checks do to a sample can reach one. The lower its
        // number the newer it is, which is the page's order.
        DevServer(id: .init(pid: 10_000_000 + pid, started: noon - Double(pid)), project: "site-\(pid)", folder: "/Users/me/site-\(pid)",
                  tool: "node", ports: ports, owner: owner, session: session)
    }

    private static func sizes() {
        let width = NotchDevServersView.width
        func height(_ servers: [DevServer]?, _ width: CGFloat = NotchDevServersView.width) -> CGFloat {
            NotchDevServersView.contentHeight(servers, width: width)
        }
        let one = height([server(1)]), two = height([server(1), server(2)])
        precondition(one == height([server(1, ports: [3000, 5173])]) && two > one, "the page grows with its rows")
        precondition(height([server(1), server(2, owner: .unknown)]) > two, "and with a second heading")
        let crowd = height((0..<20).map { server($0) })
        precondition(crowd == height((0..<40).map { server($0) }) && crowd > height((0..<3).map { server($0) }),
                     "up to a limit, then it scrolls")
        precondition(height(nil) == height([]), "the page does not jump when the first scan finds nothing")
        // Every port stays whole: a row's ports fit beside its text, or it gets lines for all of them.
        for width in [320, 360, width, 900] as [CGFloat] {
            for count in 1...24 {
                let layout = DevServerRowLayout(ports: count, pageWidth: width)
                let perLine = layout.isBeside ? count : layout.columns
                let used = CGFloat(perLine) * (DevServerRowLayout.portWidth + DevServerRowLayout.portSpacing)
                precondition(used <= width - 2 * NotchDevServersView.padding, "\(count) ports at \(width) pt")
            }
        }
        precondition(DevServerRowLayout(ports: 1, pageWidth: 360).isBeside)
        precondition(DevServerRowLayout(ports: 9, pageWidth: width).height > DevServerRowLayout(ports: 1, pageWidth: width).height)
    }

    // MARK: Scanning

    /// Hands over a list and notes how it was asked for.
    private final class Scanner: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [DevServer] = []
        private var running = 0
        private var scans = 0
        private var overlapped = false
        private var ranOnMain = false

        var count: Int { lock.withLock { scans } }
        var ranAlone: Bool { lock.withLock { !overlapped } }
        var ranOffMain: Bool { lock.withLock { !ranOnMain } }

        func show(_ servers: [DevServer]) { lock.withLock { list = servers } }

        func scan() -> [DevServer] {
            lock.withLock {
                scans += 1
                running += 1
                if running > 1 { overlapped = true }
                if Thread.isMainThread { ranOnMain = true }
            }
            Thread.sleep(forTimeInterval: 0.02)
            return lock.withLock {
                running -= 1
                return list
            }
        }
    }

    @MainActor
    private static func wait(_ seconds: Double = 5, until done: () -> Bool) async {
        for _ in 0..<Int(seconds * 100) where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @MainActor
    private static func scanning() async throws {
        DevServers.scanInterval = .milliseconds(10)
        DevServers.stoppingScanInterval = .milliseconds(10)
        DevServers.patience = .milliseconds(150)
        let scanner = Scanner(), model = DevServers()
        model.scan = { scanner.scan() }
        let first = server(1), second = server(2)
        scanner.show([first, second])
        try await Task.sleep(for: .milliseconds(60))
        precondition(scanner.count == 0 && model.servers == nil, "nothing is scanned before the page is open")
        for _ in 0..<20 {
            model.show(to: .page)
            try await Task.sleep(for: .milliseconds(5))
            model.show(to: nil)
        }
        model.show(to: .page)
        await wait { model.servers != nil && scanner.count > 3 }
        precondition(model.servers == [first, second])
        precondition(scanner.ranAlone && scanner.ranOffMain, "scans run one at a time, off the main thread")

        model.stop(first.id)
        precondition(model.stopPhases.isEmpty, "nothing is stopped without asking")
        model.askToStop(first.id)
        model.askToStop(second.id)
        precondition(model.stopPhases == [second.id: .confirming], "one question at a time")
        model.keepRunning(second.id)
        precondition(model.stopPhases.isEmpty)
        model.askToStop(first.id)
        model.show(to: nil)
        precondition(model.stopPhases.isEmpty, "leaving the page takes the question back")
        try await Task.sleep(for: .milliseconds(100))
        let count = scanner.count
        try await Task.sleep(for: .milliseconds(100))
        precondition(scanner.count == count, "a closed page does not scan")

        model.show(to: .page)
        model.askToStop(first.id)
        model.stop(first.id)
        guard case .stopping = model.stopPhases[first.id] else { preconditionFailure("stopping shows at once") }
        await wait { model.stopPhases[first.id] == .refused }
        precondition(model.stopPhases[first.id] == .refused && model.servers?.contains(first) == true, "a server that stays says so")
        scanner.show([second])
        await wait { model.servers == [second] }
        precondition(model.servers == [second] && model.stopPhases.isEmpty, "one that ends leaves, with its question")
        model.show(to: nil)
        precondition(scanner.ranAlone, "stopping a server starts no second scan beside the first")
    }

    /// The circle's own scans, and the count that comes and goes.
    @MainActor
    private static func circle() async throws {
        DevServers.scanInterval = .milliseconds(10)
        DevServers.circleScanInterval = .seconds(60)
        DevServers.newsDelay = .milliseconds(20)
        let scanner = Scanner(), model = DevServers()
        model.scan = { scanner.scan() }
        var changes = 0
        model.onForgottenChange = { changes += 1 }
        func forgotten() -> [String] { model.forgotten.map(\.project) }
        let left = server(1, owner: .agent(.claude, .unknown), session: "claude:left"), mine = server(2)
        let other = server(3, owner: .agent(.claude, .unknown), session: "claude:other"), ended = server(4, owner: .agent(.claude, .ended))
        scanner.show([left, mine, other])

        model.show(to: .circle)
        await wait { model.servers != nil }
        try await Task.sleep(for: .milliseconds(150))
        precondition(scanner.count == 1, "the circle scans at once, then once a minute")
        precondition(forgotten().isEmpty && changes == 0, "agents nobody heard from leave nothing forgotten")
        model.endTurn(of: "claude:left", at: .now - 31 * 60)
        precondition(forgotten() == ["site-1"] && changes == 1, "one idle for longer than the limit does")
        model.endTurn(of: "claude:other")
        precondition(forgotten() == ["site-1"], "one that just became idle does not")
        scanner.show([left, mine, other, ended])
        await wait { scanner.count == 2 && forgotten().count == 2 }
        precondition(scanner.count == 2 && forgotten() == ["site-4", "site-1"] && changes == 1, "the end of a turn brings one more scan, soon")
        model.reminder = .ended
        precondition(forgotten() == ["site-4"], "the setting counts again without a scan")
        model.reminder = .idle30
        model.setWorking(["claude:left"])
        precondition(forgotten() == ["site-4"], "a server leaves as soon as its agent works again")
        scanner.show([left, mine, other])
        model.endTurn(of: "claude:other")
        await wait { forgotten().isEmpty }
        precondition(forgotten().isEmpty && changes == 2, "the last to end takes the circle with it")

        let scans = scanner.count
        for _ in 0..<5 {
            model.show(to: nil)
            model.show(to: .circle)
        }
        try await Task.sleep(for: .milliseconds(100))
        precondition(scanner.count == scans, "a bar that slides out and in does not scan more often")
        model.show(to: .page)
        await wait { scanner.count > scans + 3 }
        precondition(scanner.count > scans + 3, "the page scans at its own pace")
        model.show(to: nil)
        try await Task.sleep(for: .milliseconds(100))
        let closed = scanner.count
        model.endTurn(of: "claude:left")
        try await Task.sleep(for: .milliseconds(100))
        precondition(scanner.count == closed, "news of a session does not scan for nobody")

        // A server asked to end is followed after the page closes, so the circle does not keep it for a minute.
        scanner.show([ended])
        model.show(to: .page)
        await wait { forgotten() == ["site-4"] }
        model.askToStop(ended.id)
        model.stop(ended.id)
        model.show(to: .circle)
        scanner.show([])
        await wait(2) { forgotten().isEmpty }
        precondition(forgotten().isEmpty, "a server stopped just before leaves the circle soon")
        model.show(to: nil)
        precondition(scanner.ranAlone && scanner.ranOffMain, "scans for the circle and the page never overlap")
    }

    // MARK: The page

    @MainActor
    private static func pageAndPanel() async {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.motion = .off
        controller.compactDevServers = .off
        let scanner = Scanner(), model = controller.devServers
        model.scan = { scanner.scan() }
        precondition(NotchTab.apps.contains(.devServers) && !controller.pinnedApps.contains(.devServers),
                     "the page is in App Manager and not pinned at first")
        precondition(SettingsLanguage.english.text(NotchTab.devServers.title) == "Dev Servers")

        func expect(_ scans: Bool, _ name: String) async {
            // A scan under way when the page closed may still end.
            if !scans { try? await Task.sleep(for: .milliseconds(100)) }
            let count = scanner.count
            await wait(scans ? 5 : 0.1) { scanner.count > count + 1 }
            precondition(scans ? scanner.count > count + 1 : scanner.count == count, name)
        }
        controller.selectedTab = .devServers
        await expect(false, "choosing the page while the panel is closed does not scan")
        controller.toggle()
        await expect(true, "opening the panel on the page scans")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenLocked))
        await expect(false, "a locked screen stops it")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenUnlocked))
        await expect(true, "and unlocking goes on")
        controller.selectedTab = .timer
        await expect(false, "another tab stops it")
        controller.selectedTab = .devServers
        await expect(true, "coming back goes on")

        // The panel follows the rows. It is never shown.
        if !NSScreen.screens.isEmpty {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            controller.panel = panel
            for servers in [[server(1)], [server(1), server(2), server(3)], []] {
                scanner.show(servers)
                await wait { model.servers == servers }
                let page = NotchDevServersView.contentHeight(servers, width: panel.frame.width)
                precondition(panel.frame.height == controller.cameraInset + NotchView.headerHeight + page,
                             "\(servers.count) servers: the panel is \(panel.frame.height) high and the page \(page)")
            }
        }
        controller.toggle()
        await expect(false, "a collapsed panel does not scan when the circle is off")
    }

    /// When the collapsed bar scans, and that the circle does not move it.
    @MainActor
    private static func circleAndPanel() async {
        DevServers.circleScanInterval = .milliseconds(10)
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.motion = .off
        controller.hidesInFullScreen = false
        controller.menuBarIcons.read = { [] }
        let scanner = Scanner()
        controller.devServers.scan = { scanner.scan() }
        func expect(_ scans: Bool, _ name: String) async {
            if !scans { try? await Task.sleep(for: .milliseconds(100)) }
            let count = scanner.count
            await wait(scans ? 5 : 0.1) { scanner.count > count + 1 }
            precondition(scans ? scanner.count > count + 1 : scanner.count == count, name)
        }
        controller.compactDevServers = .off
        await expect(false, "nothing is scanned with the circle off and the page closed")
        controller.compactDevServers = .idle30
        await expect(true, "turning it on scans while collapsed")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenLocked))
        await expect(false, "a locked screen stops it")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenUnlocked))
        await expect(true, "and unlocking goes on")
        controller.toggle()
        await expect(false, "an open panel has no circle to count for")
        controller.toggle()
        await expect(true, "a collapsed one has")

        let bare = controller.compactDiscSpace
        let ended = server(1, owner: .agent(.claude, .ended))
        scanner.show([ended, server(2)])
        await wait { controller.showsCompactDevServers }
        precondition(controller.showsCompactDevServers && controller.compactDiscSpace > bare, "a forgotten server brings the circle")
        controller.compactDevServers = .off
        precondition(!controller.showsCompactDevServers && controller.compactDiscSpace == bare, "turning it off gives the space back at once")

        // Whatever the bar shows and however it grows, it stays under the notch. The panel is never shown.
        if let screen = NSScreen.screens.first {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            controller.panel = panel
            func middle() -> CGFloat {
                (panel.frame.minX + controller.compactDiscSpace + panel.frame.maxX - controller.petWidth - controller.noticeWidth) / 2
            }
            for content in [CompactContent.status, .none, .music, .agents] {
                controller.compactContent = content
                let frame = panel.frame, center = middle(), width = controller.collapsedWidth
                controller.compactDevServers = .ended
                await wait { controller.showsCompactDevServers }
                let space = controller.compactDiscSpace
                precondition(space > 0 && panel.frame.width == frame.width + space, "the circle takes room on the left of \(content)")
                precondition(middle() == center && controller.collapsedWidth == width && panel.frame.maxY == frame.maxY,
                             "and leaves the bar where it was, with \(content) on \(screen.localizedName)")
                controller.compactDevServers = .off
                precondition(panel.frame == frame, "which is where it stays without the circle")
            }
            controller.compactDevServers = .ended
            controller.autoHide = true
            controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
            precondition(controller.isTucked)
            await expect(false, "a tucked bar does not scan")
        }
        controller.devServers.show(to: nil)
    }

    // MARK: Real servers

    private struct Failure: Error, CustomStringConvertible { let description: String }

    /// Throws instead of ending the check on the spot, so its servers and folder are cleaned up.
    private static func check(_ passed: Bool, _ name: String) throws {
        if !passed { throw Failure(description: "FAIL " + name) }
    }

    /// A server this check started: itself, in a folder of its own and with only the environment it is given.
    private final class Child {
        let process = Process()
        private let input = Pipe()
        private(set) var ports: [UInt16] = []
        var pid: pid_t { process.processIdentifier }

        init(_ program: URL = Bundle.main.executableURL!, in folder: URL, ports count: Int = 1, after script: [String] = [],
             environment: [String: String], isStubborn: Bool = false) throws {
            process.executableURL = program
            process.arguments = script + ["--serve", "\(count)"] + (isStubborn ? ["--stubborn"] : [])
            process.currentDirectoryURL = folder
            process.environment = ["PATH": "/usr/bin:/bin"].merging(environment) { _, new in new }
            let output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            try process.run()
            var line = Data()
            while line.last != UInt8(ascii: "\n") {
                let data = output.fileHandleForReading.availableData
                if data.isEmpty { throw Failure(description: "FAIL a server of the check did not start") }
                line += data
            }
            ports = String(decoding: line, as: UTF8.self).split(whereSeparator: \.isWhitespace).compactMap { UInt16($0) }.sorted()
        }

        /// It is this check's own, so it may be ended the hard way.
        func end() {
            if process.isRunning { kill(pid, SIGKILL) }
            process.waitUntilExit()
        }
    }

    /// Listens until it is stopped, or until the check that holds the other end of its input has ended.
    private static func serve(ports count: Int, ignoresStop: Bool) -> Never {
        if ignoresStop { signal(SIGTERM, SIG_IGN) }
        var ports: [String] = []
        for _ in 0..<count {
            let listener = socket(AF_INET, SOCK_STREAM, 0)
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_addr.s_addr = inet_addr("127.0.0.1")
            var size = socklen_t(MemoryLayout<sockaddr_in>.size)
            let isListening = withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(listener, $0, size) == 0 && listen(listener, 4) == 0 && getsockname(listener, $0, &size) == 0
                }
            }
            guard isListening else { exit(1) }
            ports.append("\(UInt16(bigEndian: address.sin_port))")
        }
        print(ports.joined(separator: " "))
        fflush(stdout)
        while readLine() != nil {}
        exit(0)
    }

    @MainActor
    private static func realServers() async throws {
        let files = FileManager.default
        let scratch = files.homeDirectoryForCurrentUser.appendingPathComponent(".boughmate-check-" + UUID().uuidString)
        defer { try? files.removeItem(at: scratch) }
        func folder(_ name: String) throws -> URL {
            let url = scratch.appendingPathComponent(name)
            try files.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        var children: [Child] = []
        defer { children.forEach { $0.end() } }
        func start(_ child: Child) -> Child {
            children.append(child)
            return child
        }
        // An agent that has ended, and one that still runs: this check.
        let ended = Process()
        ended.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try ended.run()
        ended.waitUntilExit()
        let secret = "do-not-read-\(UUID().uuidString)"
        func claude(_ pid: pid_t, _ session: String = "other") -> [String: String] {
            ["API_TOKEN": secret, "CLAUDECODE": "1", "CLAUDE_PID": "\(pid)", "CLAUDE_CODE_SESSION_ID": session]
        }

        let mine = start(try Child(in: folder("mine"), environment: [:]))
        let busy = start(try Child(in: folder("busy"), ports: 3, environment: claude(getpid(), "busy")))
        let forgotten = start(try Child(in: folder("forgotten"), environment: claude(ended.processIdentifier, "busy"), isStubborn: true))
        let codex = start(try Child(in: folder("codex"), environment: ["CODEX_SANDBOX": "seatbelt"]))
        let hidden = start(try Child(in: files.temporaryDirectory, environment: claude(getpid())))
        // This check under the name of an interpreter, with a secret among its arguments.
        let node = scratch.appendingPathComponent("node")
        try files.copyItem(at: Bundle.main.executableURL!, to: node)
        let vite = start(try Child(node, in: folder("vite"), after: ["node_modules/.bin/vite", "--token", secret], environment: [:]))

        DevServers.scanInterval = .milliseconds(100)
        DevServers.patience = .milliseconds(600)
        let model = DevServers()
        model.reminder = .ended
        model.show(to: .page)
        defer { model.show(to: nil) }
        await wait { model.servers != nil }
        func row(_ child: Child) -> DevServer? { model.servers?.first { $0.id.pid == child.pid } }

        try check(row(mine)?.owner == .person && row(mine)?.project == "mine", "a server from a clean environment is the person's")
        try check(row(busy)?.owner == .agent(.claude, .unknown), "one with the marks of a running agent is that agent's")
        model.setWorking(["claude:busy"])
        try check(row(busy)?.owner == .agent(.claude, .working), "and its session says what that agent does")
        try check(row(busy)?.ports == busy.ports && busy.ports.count == 3, "its ports are all there")
        try check(row(vite)?.tool == "vite", "a script is called by its own name, not by what runs it")
        try check(row(busy)?.tool == "DevServersCheck" && abs(row(busy)!.id.started.timeIntervalSinceNow) < 60, "with its program and start")
        try check(row(busy)?.folder.hasSuffix("/busy") == true, "and its folder")
        try check(row(forgotten)?.owner == .agent(.claude, .ended), "one whose agent has ended says so")
        try check(model.forgotten.contains { $0.id.pid == forgotten.pid } && !model.forgotten.contains { [mine.pid, busy.pid, codex.pid].contains($0.id.pid) },
                  "and is the one of them that counts as forgotten")
        try check(row(codex)?.owner == .agent(.codex, .unknown), "one of Codex without an ancestor does not")
        try check(row(hidden) == nil, "one outside the home folder is not listed")
        try check(!String(describing: model.servers).contains(secret), "nothing else of the arguments or the environment is kept")

        // A pid that went to another process in the meantime is left alone.
        let id = row(busy)!.id
        DevServerScan.requestStop(.init(pid: id.pid, started: id.started - 1))
        try await Task.sleep(for: .milliseconds(200))
        try check(busy.process.isRunning, "a process that only has the pid is not stopped")
        model.askToStop(id)
        model.stop(id)
        await wait { !busy.process.isRunning && row(busy) == nil }
        try check(!busy.process.isRunning && busy.process.terminationReason == .uncaughtSignal && busy.process.terminationStatus == SIGTERM,
                  "stopping ends it with SIGTERM")
        try check(row(busy) == nil && model.stopPhases.isEmpty, "and its row goes away")

        let stubborn = row(forgotten)!.id
        model.askToStop(stubborn)
        model.stop(stubborn)
        await wait { model.stopPhases[stubborn] == .refused }
        try check(model.stopPhases[stubborn] == .refused && forgotten.process.isRunning, "one that ignores it stays and says so")
        try check(mine.process.isRunning && codex.process.isRunning, "the others are not touched")
    }
}
