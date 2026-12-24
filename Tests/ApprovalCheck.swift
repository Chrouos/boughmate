import Foundation

/// Answering approvals from the notch: what the hook prints, what the card shows, how the hook
/// notices an answer given in Claude Code's terminal, and the socket between hook and app.
@main
enum ApprovalCheck {
    @MainActor
    static func main() throws {
        checkOutput()
        checkRequests()
        try checkTranscript()
        try checkSocket()
        checkSessions()
        print("Approval checks passed")
    }

    /// Requests as the socket brings them, to a controller that never opens its panel.
    @MainActor
    private static func checkSessions() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.sounds.isEnabled = false
        controller.claudeNoticesEnabled = true
        controller.codexNoticesEnabled = true
        controller.approvalHookWaits = { _ in true }
        var connection = 0
        func ask(_ session: String, source: String = "claude", agent: String? = nil, call: String = "x") {
            connection += 1
            var info = ["kind": "PermissionRequest", "source": source, "session": session,
                        "id": "\(session):\(connection)", "call": call]
            info["agent"] = agent
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: connection, info: info,
                request: AgentApproval.Request(tool: "Bash", summary: call), wait: 60))
        }
        func event(_ kind: String, _ session: String, helpers: String? = nil) {
            var info = ["kind": kind, "source": "claude", "session": session]
            info["helpers"] = helpers
            if kind == "Stop" { info["id"] = session + ":" + UUID().uuidString }
            controller.handleAgentEvent(info)
        }
        func isAsking(_ key: String) -> Bool {
            controller.agentSessions[key]?.state == .askedForApproval && controller.pendingApprovals[key] != nil &&
                controller.notices.current?.sessionID == key && controller.notices.current?.kind == .approval
        }

        // A subagent in the background still waits when its agent's turn ends and a new one begins.
        event("UserPromptSubmit", "a")
        ask("a", agent: "h1")
        event("Stop", "a", helpers: "h1,h2")
        precondition(isAsking("claude:a") && controller.agentSessions["claude:a"]?.isAwaitingHelpers == true &&
                     controller.notices.waiting.isEmpty, "the reply neither replaces nor settles the subagent's request")
        event("UserPromptSubmit", "a")
        precondition(isAsking("claude:a"), "nor does a new prompt")
        event("Stop", "a", helpers: "h1")
        controller.answerApproval(session: "claude:a", allow: true)
        precondition(controller.agentSessions["claude:a"]?.state == .working && controller.notices.current == nil)
        event("Stop", "a")
        precondition(controller.notices.current?.kind == .reply, "the agent's last reply is announced")
        controller.dismissNotice()

        // Its subagent is back, or the agent itself asked: the end of the turn settles it.
        for asker in ["h1", nil] {
            event("UserPromptSubmit", "b")
            ask("b", agent: asker)
            event("Stop", "b", helpers: "h2")
            precondition(controller.pendingApprovals.isEmpty && controller.agentSessions["claude:b"]?.state == .working &&
                         controller.notices.current?.kind == .reply, "a request nobody waits on goes with the turn")
            controller.dismissNotice()
        }
        // The question went back to the terminal, and the subagent still waits there after the reply.
        event("UserPromptSubmit", "c")
        controller.receiveReport(AgentReport(session: "claude:c", step: .helperStarted(id: "h1", name: nil)))
        ask("c", agent: "h1")
        controller.approvesInNotch = false
        precondition(controller.pendingApprovals.isEmpty && controller.agentSessions["claude:c"]?.state == .askedForApproval)
        controller.approvesInNotch = true
        for (kind, helpers) in [("Stop", "h1"), ("UserPromptSubmit", nil), ("Stop", "h1")] {
            event(kind, "c", helpers: helpers)
            precondition(controller.agentSessions["claude:c"]?.state == .askedForApproval && controller.notices.current?.kind == .approval,
                         "the notice stays while the request is open")
        }
        controller.receiveReport(AgentReport(session: "claude:c", step: .resolved(helper: "h1", call: nil)))
        precondition(controller.agentSessions["claude:c"]?.state == .working && controller.notices.current == nil)
        event("Stop", "c")
        precondition(controller.notices.current?.kind == .reply)
        controller.dismissNotice()

        // Two calls side by side from one asker: the second takes the card and the first goes to the terminal.
        ask("d", source: "codex", call: "one")
        ask("d", source: "codex", call: "two")
        precondition(controller.pendingApprovals["codex:d"]?.call == "two")
        controller.answerApproval(session: "codex:d", allow: true)
        precondition(controller.agentSessions["codex:d"]?.state == .askedForApproval && controller.notices.current?.kind == .approval,
                     "the hand stays up for the call left in the terminal")
        ask("d", source: "codex", call: "three")
        controller.receiveReport(AgentReport(session: "codex:d", step: .resolved(helper: nil, call: "one")))
        precondition(isAsking("codex:d"), "a result for one call leaves the other's buttons")
        controller.receiveReport(AgentReport(session: "codex:d", step: .resolved(helper: nil, call: "three")))
        precondition(controller.agentSessions["codex:d"]?.state == .working && controller.pendingApprovals.isEmpty &&
                     controller.notices.current == nil)

        // Codex declined the first in its own window, which sends no result, before the second came.
        ask("e", source: "codex", call: "one")
        controller.answerApprovalInAgent(controller.notices.current!)
        ask("e", source: "codex", call: "two")
        controller.answerApproval(session: "codex:e", allow: true)
        precondition(controller.agentSessions["codex:e"]?.state == .working && controller.notices.current == nil,
                     "a request already dealt with does not keep the hand up")
    }

    private static func object(_ data: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func decision(_ data: Data) -> [String: Any]? {
        (object(data)?["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any]
    }

    private static func checkOutput() {
        precondition(AgentApproval.output(.pass) == Data("{}".utf8), "no answer lets the agent ask as usual")
        let allow = AgentApproval.output(.allow)
        precondition((object(allow)?["hookSpecificOutput"] as? [String: Any])?["hookEventName"] as? String == "PermissionRequest")
        precondition(decision(allow) as NSDictionary? == ["behavior": "allow"],
                     "an allow carries nothing Codex would refuse: no updatedInput, updatedPermissions or interrupt")
        precondition(decision(AgentApproval.output(.deny)) as NSDictionary? ==
                     ["behavior": "deny", "message": AgentApproval.denialMessage])
        precondition(AgentApproval.hookTimeout(for: .codex) > Int(AgentApproval.waitLimit(for: .codex)) &&
                     AgentApproval.hookTimeout(for: .claude) > Int(AgentApproval.waitLimit(for: .claude)),
                     "the hook always answers before the agent gives up on it")
        precondition(AgentApproval.waitLimit(for: .codex) == 60, "Codex waits on the hook, so it hands over after a minute")
    }

    private static func input(_ tool: String, _ toolInput: [String: Any], cwd: String = "/w/app",
                              extra: [String: Any] = [:]) -> Data {
        var event: [String: Any] = ["hook_event_name": "PermissionRequest", "session_id": "s1", "turn_id": "t1",
                                    "cwd": cwd, "tool_name": tool, "tool_input": toolInput]
        event.merge(extra) { $1 }
        return try! JSONSerialization.data(withJSONObject: event)
    }

    private static func checkDiffs() {
        func diff(_ tool: String, _ input: [String: Any], _ current: RequestDiff.Current = .missing) -> String? {
            RequestDiff.text(tool: tool, input: input, shortPath: { $0 }, current: { _ in current })
        }
        let old = (1...20).map(String.init).joined(separator: "\n")
        let write: [String: Any] = ["file_path": "/a", "content": old.replacingOccurrences(of: "10", with: "ten")]
        precondition(diff("Write", write, .text(old)) == "@ …\n 8\n 9\n-10\n+ten\n 11\n 12\n@ …", "lines far from a change are left out")
        precondition(diff("Write", ["file_path": "/a", "content": "x\ny"]) == "+x\n+y", "a new file is all new")
        precondition(diff("Write", ["file_path": "/a", "content": "x"], .unreadable) == "@ overwrite: true\n+x",
                     "losing a file that cannot be shown is said")
        precondition(diff("Write", ["file_path": "/a", "content": ""], .text("a\nb\n")) == "-a\n-b", "emptying a file shows what goes")
        precondition(diff("Write", ["file_path": "/a", "content": "x\ny\n"]) == "+x\n+y" &&
                     diff("Write", ["file_path": "/a", "content": "x"], .text("")) == "+x", "the newline that ends a file is not a line")
        precondition(diff("Edit", ["old_string": "a", "new_string": "a\n"]) == " a\n+", "a newline an edit adds shows")
        precondition(diff("Edit", ["old_string": "caf\u{E9}", "new_string": "cafe\u{301}"]) == "-caf\u{E9}\n+cafe\u{301}",
                     "text that looks the same but is written differently is a change")
        precondition(diff("Edit", ["old_string": "a\r\nb", "new_string": "a\nb"]) == "-a␍\n+a\n b", "a changed line ending shows")
        precondition(diff("MultiEdit", ["edits": [["old_string": "a", "new_string": "b"], ["old_string": "c", "new_string": "", "replace_all": true]]])
                     == "@ 1/2\n-a\n+b\n@ 2/2 · replace_all: true\n-c")
        precondition(diff("NotebookEdit", ["new_source": "", "cell_id": "c1", "edit_mode": "delete"]) == "@ cell_id: c1 · edit_mode: delete")
        precondition(diff("NotebookEdit", ["new_source": "x", "cell_id": "c1"]) == "@ cell_id: c1 · edit_mode: replace · overwrite: true\n+x",
                     "a cell is replaced unless the call says otherwise")
        precondition(diff("Bash", ["command": "ls"]) == nil && diff("Edit", ["file_path": "/a"]) == nil)
        let long = (0..<4000).map { "a\($0)" }.joined(separator: "\n"), other = (0..<4000).map { "b\($0)" }.joined(separator: "\n")
        let whole = RequestDiff.compare(long, other)
        precondition(whole.count == 8000 && RequestDiff.counts(whole.joined(separator: "\n")) == (4000, 4000))
        precondition(ApprovalRequestText.blocks(" a\n-b\n-c\n+d").map(\.text) == [" a", "-b\n-c", "+d"])

        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        precondition(RequestDiff.read(file.path) == .missing)
        try! Data("hi".utf8).write(to: file)
        precondition(RequestDiff.read(file.path) == .text("hi"))
        try! Data([0xFF, 0xFE, 0x00]).write(to: file)
        precondition(RequestDiff.read(file.path) == .unreadable && RequestDiff.read("/dev/null") == .unreadable)
        try! FileManager.default.removeItem(at: file)
    }

    private static func checkRequests() {
        precondition(AgentApproval.isApprovalRequest(input("Bash", [:])))
        precondition(!AgentApproval.isApprovalRequest(Data(#"{"hook_event_name":"Stop","session_id":"s"}"#.utf8)))
        for tool in ["AskUserQuestion", "ExitPlanMode"] {
            precondition(AgentApproval.request(from: input(tool, [:])) == nil, "\(tool) needs more than yes or no")
        }
        let bash = AgentApproval.request(from: input("Bash", ["command": "rm -rf build", "description": "Remove the build"]))
        precondition(bash == AgentApproval.Request(tool: "Bash", summary: "rm -rf build", detail: "Remove the build"))
        precondition(AgentApproval.request(from: input("Bash", ["command": "ls", "dangerouslyDisableSandbox": true]))?.summary
                     == "ls\ndangerouslyDisableSandbox: true", "leaving the sandbox is part of the request")
        let same = AgentApproval.request(from: input("Bash", ["command": "ls", "description": "ls"]))
        precondition(same?.detail == nil, "a reason that repeats the command is not shown twice")
        let patch = "*** Begin Patch\n*** Update File: /w/app/Sources/a.swift\n@@\n-x\n+y\n*** Add File: notes.md\n+hi\n*** End Patch"
        precondition(AgentApproval.request(from: input("apply_patch", ["command": patch]))?.summary ==
                     "Sources/a.swift, notes.md", "a patch shows the files it touches, inside the project relative to it")
        precondition(AgentApproval.request(from: input("apply_patch", ["command": patch]))?.diff ==
                     "@ Update File: Sources/a.swift\n@@\n-x\n+y\n@ Add File: notes.md\n+hi", "and what it does to each")
        precondition(AgentApproval.request(from: input("Edit", ["file_path": "/w/app/README.md"]))?.summary == "README.md")
        let edit = AgentApproval.request(from: input("Edit", ["file_path": "/w/app/a", "old_string": "a\nb\nc", "new_string": "a\nB\nc",
                                                              "replace_all": true]))
        precondition(edit?.summary == "a\nreplace_all: true" && edit?.diff == " a\n-b\n+B\n c", "an edit shows what it changes")
        precondition(AgentApproval.request(from: input("Edit", ["file_path": "/w/app/a", "old_string": "",
                                                                "new_string": String(repeating: "a", count: 13_000)])) == nil,
                     "a change too long to show stays in the agent")
        precondition(AgentApproval.request(from: input("Edit", ["file_path": "/w/app/a", "old_string": "",
                                                                "new_string": String(repeating: "\n", count: 700)])) == nil)
        checkDiffs()
        precondition(AgentApproval.request(from: input("Write", ["file_path": "/elsewhere/x"]))?.summary == "/elsewhere/x")
        precondition(AgentApproval.request(from: input("WebFetch", ["url": "https://example.com"]))?.summary ==
                     "https://example.com")
        let mcp = AgentApproval.request(from: input("mcp__github__create_issue", ["title": "Bug"]))
        precondition(mcp?.tool == "github › create_issue" && mcp?.summary == "title: Bug")
        let issue = AgentApproval.request(from: input("mcp__github__create_issue", ["title": "Bug", "path": "a", "draft": true]))
        precondition(issue?.summary == "draft: true\npath: a\ntitle: Bug", "every argument of an unknown tool is shown")
        let long = AgentApproval.request(from: input("Bash", ["command": String(repeating: "a", count: 5000)]))
        precondition(long?.summary.count == 5000, "a long command is never cut")
        precondition(AgentApproval.request(from: input("Bash", ["command": String(repeating: "a", count: 20_000)])) == nil,
                     "one too long to show stays in the agent")
    }

    private static func line(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object) + Data([0x0A])
    }

    private static func call(_ id: String, _ command: String) -> Data {
        line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": id, "name": "Bash",
                                                              "input": ["command": command]]]]])
    }

    private static func result(_ id: String) -> Data {
        line(["type": "user", "message": ["content": [["type": "tool_result", "tool_use_id": id, "content": "ok"]]]])
    }

    private static func append(_ data: Data, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    private static func checkTranscript() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("session.jsonl")

        // An earlier identical call already has its result, so the watch waits for the new one.
        try (call("old", "make") + result("old")).write(to: file)
        var watch = try require(TranscriptWatch(path: file.path, tool: "Bash", input: ["command": "make"]))
        precondition(watch.callID == nil && !watch.isAnswered())
        try append(call("other", "ls") + result("other"), to: file)
        precondition(!watch.isAnswered(), "another call's result is not this one's")
        try append(call("new", "make"), to: file)
        precondition(!watch.isAnswered() && watch.callID == "new", "the call can be written after the hook starts")
        // A line written in two parts is read once it is whole.
        let answer = result("new")
        try append(answer.prefix(20), to: file)
        precondition(!watch.isAnswered())
        try append(answer.dropFirst(20), to: file)
        precondition(watch.isAnswered(), "answered in the terminal")

        // The usual order: the call is in the transcript before the hook starts.
        let second = folder.appendingPathComponent("second.jsonl")
        try call("waiting", "swift build").write(to: second)
        var pending = try require(TranscriptWatch(path: second.path, tool: "Bash", input: ["command": "swift build"]))
        precondition(pending.callID == "waiting" && !pending.isAnswered())
        try append(result("waiting"), to: second)
        precondition(pending.isAnswered())

        precondition(TranscriptWatch(path: "relative.jsonl", tool: "Bash", input: [:] as [String: Any]) == nil)
        precondition(TranscriptWatch(path: folder.path, tool: "Bash", input: [:] as [String: Any]) == nil,
                     "a folder is not a transcript")
        precondition(TranscriptWatch(path: folder.appendingPathComponent("missing.jsonl").path, tool: "Bash",
                                     input: [:] as [String: Any]) == nil)
    }

    private static func require<T>(_ value: T?) throws -> T {
        guard let value else { throw CocoaError(.fileReadUnknown) }
        return value
    }

    /// Runs the hook on another thread while the server answers on this one.
    @MainActor
    private static func roundTrip(_ source: NotchNotice.Source, input: Data, server: ApprovalServer, path: String,
                                  wait: TimeInterval = 5, during: @escaping (ApprovalServer.Incoming) -> Void)
        -> (output: Data, closes: [Bool], requests: [ApprovalServer.Incoming], posted: Int) {
        final class Box: @unchecked Sendable {
            var output: Data?
            var posted = 0
        }
        let box = Box()
        var closes: [Bool] = []
        var requests: [ApprovalServer.Incoming] = []
        server.onRequest = { incoming in
            requests.append(incoming)
            during(incoming)
        }
        server.onClose = { _, answered in closes.append(answered) }
        let parent = getppid()
        Thread {
            let output = AgentApproval.runHook(source: source, input: input, socketPath: path, parent: parent,
                                               wait: wait) { _ in box.posted += 1 }
            DispatchQueue.main.async { box.output = output }
        }.start()
        let deadline = Date().addingTimeInterval(wait + 5)
        while box.output == nil, Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        // Let a close the hook caused reach the server.
        // One run returns after its first event, so keep running until the time is up.
        let settled = Date().addingTimeInterval(0.2)
        while Date() < settled { RunLoop.main.run(mode: .default, before: settled) }
        return (box.output ?? Data(), closes, requests, box.posted)
    }

    @MainActor
    private static func checkSocket() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("bm-\(getpid()).sock").path
        defer { unlink(path) }
        let server = try require(ApprovalServer(path: path))
        defer { server.stop() }
        var attributes = stat()
        precondition(stat(path, &attributes) == 0 && attributes.st_mode & 0o777 == 0o600,
                     "only this user can reach the socket")

        let bash = input("Bash", ["command": "rm -rf build", "description": "Remove the build"])
        var run = roundTrip(.codex, input: bash, server: server, path: path) { server.reply($0.connection, .allow) }
        precondition(run.output == AgentApproval.output(.allow) && run.posted == 0)
        let request = try require(run.requests.first)
        precondition(request.request == AgentApproval.Request(tool: "Bash", summary: "rm -rf build",
                                                              detail: "Remove the build"))
        precondition(request.info["kind"] == "PermissionRequest" && request.info["session"] == "s1" &&
                     request.info["id"] == "s1:t1" && request.info["project"] == "app",
                     "the request carries the same news a hook event would")
        precondition(request.wait == 5)

        run = roundTrip(.claude, input: bash, server: server, path: path) { server.reply($0.connection, .deny) }
        precondition(run.output == AgentApproval.output(.deny))

        // Out of time: the hook leaves without an answer and the agent asks as usual.
        run = roundTrip(.codex, input: bash, server: server, path: path, wait: 1) { _ in }
        precondition(run.output == AgentApproval.output(.pass) && run.closes == [false])

        // Answered in Claude Code's terminal: the hook says so and leaves.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let transcript = folder.appendingPathComponent("t.jsonl")
        try call("pending", "rm -rf build").write(to: transcript)
        let claude = input("Bash", ["command": "rm -rf build"], extra: ["transcript_path": transcript.path])
        run = roundTrip(.claude, input: claude, server: server, path: path) { _ in
            try? append(result("pending"), to: transcript)
        }
        precondition(run.output == AgentApproval.output(.pass) && run.closes == [true])

        // An older copy of the app quitting leaves the newer one's socket alone.
        let sharedPath = path + ".shared"
        let olderCopy = try require(ApprovalServer(path: sharedPath))
        let newerCopy = try require(ApprovalServer(path: sharedPath))
        olderCopy.stop()
        let reached = LocalSocket.connect(to: sharedPath)
        precondition(reached != nil, "the newer copy still answers")
        if let reached { close(reached) }
        newerCopy.stop()
        precondition(!FileManager.default.fileExists(atPath: sharedPath), "the last copy cleans up its socket")

        // Questions and plans never wait; they arrive as news.
        run = roundTrip(.claude, input: input("AskUserQuestion", [:]), server: server, path: path) { _ in }
        precondition(run.output == AgentApproval.output(.pass) && run.requests.isEmpty && run.posted == 1)

        // No app listening: the hook answers at once and the event still goes out as news.
        let started = Date()
        let alone = AgentApproval.runHook(source: .codex, input: bash, socketPath: path + ".missing", wait: 30) { _ in }
        precondition(alone == AgentApproval.output(.pass) && Date().timeIntervalSince(started) < 1)
    }
}
