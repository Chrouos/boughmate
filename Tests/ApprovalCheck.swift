import Foundation

/// Answering approvals from the notch: what the hook prints, what the card shows, how the hook
/// notices an answer given in Claude Code's terminal, and the socket between hook and app.
@main
enum ApprovalCheck {
    @MainActor
    static func main() throws {
        checkOutput()
        checkRequests()
        checkForms()
        checkPlanText()
        try checkTranscript()
        try checkSocket()
        checkSessions()
        checkCard()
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

        // One session's request the terminal still has does not cover another's, once the one in front is answered.
        ask("quiz")
        ask("shop", agent: "h1", call: "1")
        ask("shop", agent: "h2", call: "2")
        precondition(isAsking("claude:shop") && controller.pendingApprovals["claude:quiz"] != nil)
        controller.answerApproval(session: "claude:shop", allow: true)
        precondition(controller.agentSessions["claude:shop"]?.state == .askedForApproval && isAsking("claude:quiz"))
        event("Interrupt", "shop")
        controller.answerApproval(session: "claude:quiz", allow: true)
        event("Interrupt", "quiz")
        precondition(controller.notices.current == nil && controller.pendingApprovals.isEmpty)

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
            precondition(AgentApproval.request(from: input(tool, [:])) == nil, "\(tool) with nothing to show stays in the agent")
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
        for (command, effects) in [
            ("ls -la", []), ("echo 'platform' && grep -rn rm Sources", []), ("git status && git log -3", []), ("swift build", []),
            ("rm -f $U/*.png", [.deletes]), ("cd x && /bin/rm -rf build", [.deletes]), ("ls\nrm a", [.deletes]),
            ("find . -name '*.o' -delete", [.deletes]), ("ls | xargs -0 rm -f", [.deletes]), ("sudo rm x", [.admin, .deletes]),
            ("git -C app push origin main", [.publishes, .network]), ("git push --force", [.rewritesGit, .publishes, .network]),
            ("git reset --hard HEAD~1", [.rewritesGit]), ("FOO=1 curl -s https://example.com", [.network]),
            ("npm install left-pad", [.installs]), ("pkill -f server", [.stopsPrograms])
        ] as [(String, [RequestEffect])] {
            let found = RequestEffect.found(in: AgentApproval.Request(tool: "Bash", summary: command))
            precondition(found == effects, "\(command): \(found)")
        }
        precondition(RequestEffect.found(in: AgentApproval.Request(tool: "Bash", summary: "echo $(curl https://x)")) == [.network])
        precondition(RequestEffect.found(in: AgentApproval.Request(tool: "Bash", summary: "ls\ndangerouslyDisableSandbox: true")) == [.unsandboxed])
        precondition(RequestEffect.found(in: AgentApproval.Request(tool: "WebSearch", summary: "rm x")).isEmpty)
        let told = AgentApproval.Request(tool: "Bash", summary: "rm a\ncurl b", detail: "Clean up")
        precondition(RequestEffect.sentence(for: told, in: .traditionalChinese) == "⚠︎ 可能會：刪除檔案、連線到網路" &&
                     told.title(in: .traditionalChinese) == "執行指令" && told.commandHeading(in: .traditionalChinese) == "完整指令，共 2 行")
        precondition(AgentApproval.request(from: input("Bash", ["command": String(repeating: "a", count: 20_000)])) == nil,
                     "one too long to show stays in the agent")
    }

    // MARK: Questions and plans

    private static func option(_ label: String, _ detail: String = "why") -> [String: Any] { ["label": label, "description": detail] }

    private static func question(_ text: String, _ labels: [String], many: Bool = false) -> [String: Any] {
        ["question": text, "header": "Topic", "multiSelect": many, "options": labels.map { option($0) }]
    }

    private static let database = question("Which database?", ["Postgres", "SQLite"])
    private static let checks = question("Which checks?", ["Lint", "Unit", "E2E"], many: true)

    private static func checkForms() {
        func form(_ tool: String, _ toolInput: [String: Any]) -> ApprovalForm? {
            AgentApproval.request(from: input(tool, toolInput))?.form
        }
        func asks(_ questions: [[String: Any]]) -> ApprovalForm? { form("AskUserQuestion", ["questions": questions]) }

        let both = asks([database, checks])
        guard case .questions(let questions) = both else { preconditionFailure("two questions are read") }
        precondition(questions.map(\.text) == ["Which database?", "Which checks?"] && questions.map(\.allowsMany) == [false, true] &&
                     questions[1].options.map(\.label) == ["Lint", "Unit", "E2E"] && questions[0].options[0].detail == "why")
        precondition(ApprovalForm(message: both!.message) == both, "the app reads what the hook read")
        precondition(form("AskUserQuestion", ["questions": [database], "metadata": ["source": "remember"]]) != nil)

        // Anything the card would not show stays in the terminal.
        var preview = database, extra = database, text = database, flag = database
        preview["options"] = [["label": "A", "description": "", "preview": "+---+"], option("B")]
        extra["required"] = false
        text["question"] = " \n"
        flag["multiSelect"] = "yes"
        for (why, odd) in [("a preview", [preview]), ("an unknown field", [extra]), ("no question", [text]), ("a malformed field", [flag]),
                           ("no questions", []), ("too many", (0...4).map { question("Q\($0)", ["A"]) }),
                           ("the same question twice", [database, database]), ("two options alike", [question("Q", ["A", "A"])]),
                           ("no options", [question("Q", [])]), ("too many options", [question("Q", ["A", "B", "C", "D", "E"])]),
                           ("too long", [question("Q", [String(repeating: "a", count: 13_000)])])] {
            precondition(asks(odd) == nil, "\(why) stays in the terminal")
        }
        precondition(form("AskUserQuestion", ["questions": [database], "answers": ["Which database?": "SQLite"]]) == nil)
        precondition(form("AskUserQuestion", ["questions": "x"]) == nil && form("AskUserQuestion", ["questions": [database, "x"]]) == nil)

        precondition(form("ExitPlanMode", ["plan": "# P", "planFilePath": "/p.md"]) == .plan("# P"))
        precondition(form("ExitPlanMode", ["plan": "# P", "allowedPrompts": [["tool": "Bash", "prompt": "run tests"]]]) == nil,
                     "a plan that would grant permissions stays in the terminal")
        precondition(form("ExitPlanMode", ["plan": "  "]) == nil && form("ExitPlanMode", ["planFilePath": "/p.md"]) == nil)
        precondition(form("ExitPlanMode", ["plan": String(repeating: "a", count: 13_000)]) == nil)
        precondition(AgentApproval.request(from: input("ExitPlanMode", ["plan": "# P"]), app: AgentApproval.claudeAppID) == nil &&
                     AgentApproval.request(from: input("ExitPlanMode", ["plan": "# P"]), app: "com.apple.Terminal")?.form == .plan("# P"),
                     "the Claude app would not keep to asking before edits")
        precondition(AgentApproval.request(from: input("ExitPlanMode", ["plan": "# P"]), source: .codex) == nil,
                     "only Claude Code has these tools")

        // What goes back.
        let asked: [String: Any] = ["questions": [database, checks], "metadata": ["source": "x"]]
        let answer = decision(AgentApproval.output(.answer([[1], [2, 0]]), to: both, input: asked))
        precondition(answer as NSDictionary? == ["behavior": "allow", "updatedInput": asked.merging([
            "answers": ["Which database?": "SQLite", "Which checks?": "Lint, E2E"]]) { $1 }],
                     "the original questions go back with a label for each, several in the order shown")
        for wrong in [[[1]], [[1], []], [[0, 1], [0]], [[2], [0]], [[-1], [0]], [[1], [0], [0]]] {
            precondition(AgentApproval.output(.answer(wrong), to: both, input: asked) == Data("{}".utf8), "\(wrong) answers nothing")
        }
        precondition([.allow, .deny].allSatisfy { AgentApproval.output($0, to: both, input: asked) == Data("{}".utf8) },
                     "a question has no yes or no")
        precondition(AgentApproval.output(.answer([[0]])) == Data("{}".utf8), "nor has a command an option")
        let plan: [String: Any] = ["plan": "# P", "planFilePath": "/p.md"]
        precondition(decision(AgentApproval.output(.allow, to: .plan("# P"), input: plan)) as NSDictionary? ==
                     ["behavior": "allow", "updatedInput": plan,
                      "updatedPermissions": [["type": "setMode", "mode": "default", "destination": "session"]]],
                     "accepting a plan never returns to a mode that stops asking")
        precondition(decision(AgentApproval.output(.deny, to: .plan("# P"), input: plan)) as NSDictionary? ==
                     ["behavior": "deny", "message": AgentApproval.planReturnMessage])
        for sent in [AgentApproval.Decision.allow, .deny, .pass, .answer([[1], [0, 2]])] {
            let line = AgentApproval.encodeLine(sent.message)!
            precondition(AgentApproval.Decision(message: object(line)) == sent, "the hook reads what the app sent")
        }
        precondition(AgentApproval.Decision(message: ["decision": "answer", "choices": "x"]) == .pass &&
                     AgentApproval.Decision(message: ["decision": "later"]) == .pass && AgentApproval.Decision(message: nil) == .pass)

        // Choosing on the card.
        var draft = QuestionDraft(questions)
        draft.move(by: 1)
        precondition(draft.step == 0, "a question without an answer is not passed over")
        draft.choose(1, of: questions[0])
        precondition(draft.step == 1 && draft.choices == [[1], []] && draft.isLast && !draft.isComplete)
        draft.choose(2, of: questions[1])
        draft.choose(0, of: questions[1])
        draft.choose(2, of: questions[1])
        precondition(draft.choices == [[1], [0]] && draft.isComplete, "a second click takes an option back")
        draft.move(by: -1)
        draft.choose(0, of: questions[0])
        precondition(draft.choices == [[0], [0]] && draft.step == 1, "going back changes one answer and keeps the other")
        draft.choose(9, of: questions[1])
        draft.move(by: 1)
        precondition(draft.choices == [[0], [0]] && draft.step == 1)
    }

    private static func checkPlanText() {
        typealias Run = PlanText.Block.Run
        let blocks = PlanText.blocks("""
        # Add a **cache**

        1. Read `config.json`
        2. Write **cache.swift**
        ```swift
        let a = "**b**"
        ```
        | a | b |
        See [docs](https://example.com) and **/*.swift, **/*.md <!-- hidden -->
        """)
        precondition(blocks == [
            .init(kind: .heading, runs: [Run(text: "Add a **cache**", isBold: true)]),
            .init(kind: .body, runs: [Run(text: "1. Read "), Run(text: "config.json", isCode: true), Run(text: "\n"),
                                      Run(text: "2. Write "), Run(text: "cache.swift", isBold: true)]),
            .init(kind: .code, runs: [Run(text: "let a = \"**b**\"", isCode: true)]),
            .init(kind: .code, runs: [Run(text: "| a | b |", isCode: true)]),
            .init(kind: .body, runs: [Run(text: "See [docs](https://example.com) and **/*.swift, **/*.md <!-- hidden -->")])
        ], "links, globs and comments stay as written: \(blocks)")
        precondition(PlanText.blocks("```\na\n\nb").first?.runs.map(\.text).joined() == "a\n\nb", "an unclosed block is still shown")
        precondition(PlanText.height("a\nb", width: 440) > PlanText.height("a", width: 440))
    }

    /// The card's clicks, on a controller that never opens its panel. The card is put on show by hand.
    @MainActor
    private static func checkCard() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.sounds.isEnabled = false
        controller.claudeNoticesEnabled = true
        controller.approvalHookWaits = { _ in true }
        let key = "claude:q"
        var connection = 0
        func ask(_ questions: [[String: Any]]) {
            connection += 1
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: connection, info: ["kind": "PermissionRequest", "source": "claude", "session": "q", "id": "q:\(connection)", "call": "c"],
                request: AgentApproval.request(from: input("AskUserQuestion", ["questions": questions]))!, wait: 60))
        }
        func show(for seconds: TimeInterval) {
            controller.approvalCardShown = (controller.pendingApprovals[key]!.face, .now.addingTimeInterval(-seconds))
        }

        ask([database, checks])
        let notice = controller.notices.current!
        let first = controller.pendingApprovals[key]!
        precondition(first.question?.text == "Which database?" && !first.answersAtOnce && controller.agentSessions[key]?.state == .askedForApproval)
        controller.chooseFromCard(notice, first, option: 0)
        show(for: 0.1)
        controller.chooseFromCard(notice, first, option: 0)
        precondition(controller.pendingApprovals[key]?.draft?.choices == [[], []], "a click before the card settled chooses nothing")
        show(for: 1)
        controller.chooseFromCard(notice, first, option: 1)
        let second = controller.pendingApprovals[key]!
        precondition(second.question?.text == "Which checks?" && second.draft?.choices == [[1], []])
        controller.chooseFromCard(notice, second, option: 0)
        precondition(controller.pendingApprovals[key] == second, "a double click does not answer the next question")
        show(for: 1)
        controller.chooseFromCard(notice, first, option: 0)
        precondition(controller.pendingApprovals[key] == second, "nor does a click drawn for the one before")
        controller.sendAnswersFromCard(notice, second)
        precondition(controller.pendingApprovals[key] != nil, "nothing is sent while a question has no answer")
        controller.chooseFromCard(notice, second, option: 2)
        controller.chooseFromCard(notice, second, option: 0)
        controller.turnQuestion(notice, second, by: -1)
        precondition(controller.pendingApprovals[key]?.question?.text == "Which database?")
        show(for: 1)
        controller.turnQuestion(notice, controller.pendingApprovals[key]!, by: 1)
        show(for: 1)
        precondition(controller.pendingApprovals[key]?.draft?.choices == [[1], [2, 0]])
        controller.sendAnswersFromCard(notice, controller.pendingApprovals[key]!)
        precondition(controller.pendingApprovals.isEmpty && controller.agentSessions[key]?.state == .working && controller.notices.current == nil,
                     "sending lowers the hand and puts the card away")

        // Opened and half answered, it outlasts the news of another session.
        ask([database, checks])
        controller.reviewApproval(session: key)
        show(for: 1)
        controller.chooseFromCard(notice, controller.pendingApprovals[key]!, option: 1)
        for kind in ["UserPromptSubmit", "Stop", "PermissionRequest"] {
            controller.handleAgentEvent(["kind": kind, "source": "claude", "session": "other", "id": "other:" + kind])
        }
        precondition(controller.pendingApprovals[key]?.draft?.choices == [[1], []] && controller.notices.visible?.sessionID == key)
        // Nor does a subagent of its own session take its place. That request waits in the terminal.
        controller.receiveApproval(ApprovalServer.Incoming(
            connection: 900, info: ["kind": "PermissionRequest", "source": "claude", "session": "q", "id": "q:900", "call": "s", "agent": "h1"],
            request: AgentApproval.Request(tool: "Bash", summary: "ls"), wait: 60))
        precondition(controller.pendingApprovals[key]?.draft?.choices == [[1], []] && controller.notices.isReviewing)
        // What the terminal still has stays as a notice nobody has opened.
        controller.answerApproval(session: key, allow: false)
        precondition(controller.agentSessions[key]?.state == .askedForApproval && controller.notices.current?.sessionID == key &&
                     !controller.notices.isReviewing)
        controller.handleAgentEvent(["kind": "Interrupt", "source": "claude", "session": "q"])
        // Turned off, it goes back to the terminal.
        ask([database, checks])
        controller.approvesInNotch = false
        precondition(controller.pendingApprovals.isEmpty)
        controller.approvesInNotch = true

        // A new request took the card: a click meant for the old one does nothing to it.
        ask([database])
        let old = controller.pendingApprovals[key]!
        ask([question("Delete the data?", ["Yes", "No"])])
        show(for: 1)
        controller.chooseFromCard(controller.notices.current!, old, option: 0)
        precondition(controller.pendingApprovals[key]?.question?.text == "Delete the data?")
        let latest = controller.pendingApprovals[key]!
        precondition(latest.answersAtOnce)
        controller.chooseFromCard(controller.notices.current!, latest, option: 1)
        precondition(controller.pendingApprovals.isEmpty, "one click answers a single question")
        precondition(controller.agentSessions[key]?.state == .askedForApproval, "the one it replaced still waits in the terminal")

        // Turning the feature off hands a question back like any request.
        ask([database])
        controller.approvesInNotch = false
        precondition(controller.pendingApprovals.isEmpty && controller.agentSessions[key]?.state == .askedForApproval)
        ask([database])
        precondition(controller.pendingApprovals.isEmpty)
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

        // A question or a plan the card cannot show does not wait; it arrives as news.
        run = roundTrip(.claude, input: input("AskUserQuestion", [:]), server: server, path: path) { _ in }
        precondition(run.output == AgentApproval.output(.pass) && run.requests.isEmpty && run.posted == 1)

        // A question goes to the app whole and comes back answered.
        let asked: [String: Any] = ["questions": [database, checks]]
        run = roundTrip(.claude, input: input("AskUserQuestion", asked), server: server, path: path) {
            server.reply($0.connection, .answer([[1], [0, 1]]))
        }
        precondition(run.requests.first?.request == AgentApproval.request(from: input("AskUserQuestion", asked)))
        precondition((decision(run.output)?["updatedInput"] as? [String: Any])?["answers"] as? [String: String] ==
                     ["Which database?": "SQLite", "Which checks?": "Lint, Unit"])
        try line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "ask", "name": "AskUserQuestion",
                                                                "input": asked]]]]).write(to: transcript)
        run = roundTrip(.claude, input: input("AskUserQuestion", asked, extra: ["transcript_path": transcript.path]),
                        server: server, path: path) { _ in try? append(result("ask"), to: transcript) }
        precondition(run.output == AgentApproval.output(.pass) && run.closes == [true], "answered in the terminal first")

        // A plan is accepted as shown, and handed back once its file says something else.
        let planFile = folder.appendingPathComponent("plan.md")
        try Data("# Plan\n".utf8).write(to: planFile)
        let plan = input("ExitPlanMode", ["plan": "# Plan\n", "planFilePath": planFile.path])
        run = roundTrip(.claude, input: plan, server: server, path: path) { server.reply($0.connection, .allow) }
        precondition(decision(run.output)?["updatedPermissions"] != nil && run.requests.first?.request.form == .plan("# Plan\n"))
        run = roundTrip(.claude, input: plan, server: server, path: path) { _ in try? Data("# Other".utf8).write(to: planFile) }
        precondition(run.output == AgentApproval.output(.pass) && run.closes == [false], "an edited plan goes back to the terminal")
        run = roundTrip(.claude, input: plan, server: server, path: path) { server.reply($0.connection, .allow) }
        precondition(run.output == AgentApproval.output(.pass), "and is never accepted from the card")

        // No app listening: the hook answers at once and the event still goes out as news.
        let started = Date()
        let alone = AgentApproval.runHook(source: .codex, input: bash, socketPath: path + ".missing", wait: 30) { _ in }
        precondition(alone == AgentApproval.output(.pass) && Date().timeIntervalSince(started) < 1)
    }
}
