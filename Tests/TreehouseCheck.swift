import Foundation

/// The treehouse without a window: what a hook's input becomes, what crosses the socket, how a
/// session follows its subagents and approvals, and where everyone sits.
@main
enum TreehouseCheck {
    static func main() throws {
        steps()
        sessions()
        places()
        animals()
        turnEnds()
        approvals()
        print("Treehouse checks passed")
    }

    private static func report(_ event: [String: Any], source: NotchNotice.Source = .claude) -> AgentReport? {
        let input = event.merging(["session_id": "s"]) { old, _ in old }
        return AgentReport(source: source, input: try! JSONSerialization.data(withJSONObject: input))
    }

    private static func activity(_ tool: String, _ input: [String: Any]) -> String? {
        guard case .using(let activity, nil)? = report(["hook_event_name": "PreToolUse", "tool_name": tool, "tool_input": input])?.step
        else { return nil }
        return SettingsLanguage.traditionalChinese.format(activity.kind.format, activity.object)
    }

    private static func steps() {
        precondition(activity("Read", ["file_path": "/Users/me/app/Sources/main.swift"]) == "讀取 main.swift",
                     "a file is named without its folder")
        precondition(activity("Write", ["file_path": "/a/b.md", "content": "private"]) == "修改 b.md")
        precondition(activity("NotebookEdit", ["notebook_path": "/a/c.ipynb"]) == "修改 c.ipynb")
        precondition(activity("apply_patch", ["command": "*** Begin Patch\n*** Update File: src/a.rs\n+x"]) == "修改 a.rs")
        precondition(activity("Grep", ["pattern": "TODO"]) == "搜尋 TODO")
        precondition(activity("WebFetch", ["url": "https://example.com/a?token=1"]) == "查詢 example.com",
                     "an address keeps only its site")
        precondition(activity("Agent", ["subagent_type": "Explore", "prompt": "p"]) == "派出 Explore")
        precondition(activity("mcp__github__create_issue", [:]) == "使用 github › create_issue")
        precondition(activity("SendMessage", ["to": "reviewer", "message": "private"]) == "傳訊息給 reviewer",
                     "a message names who it goes to, never what it says")
        precondition(activity("TodoWrite", ["todos": []]) == nil && activity("Read", [:]) == nil)

        // Arguments can hold secrets, so a command is only its program and a known subcommand.
        for (command, name) in ["npm test -- --token=abc": "npm test", "cd web && CI=1 npm run build": "npm run",
                                "API_KEY=secret curl -H 'x: y' https://a.b": "curl", "/usr/bin/git status": "git status",
                                "mysql -psecret": "mysql", "echo hunter2": "echo", "git -C /x log": "git", "cd /tmp": "cd"] {
            precondition(AgentActivity.programName(command) == name, "\(command) → \(AgentActivity.programName(command))")
        }
        for command in ["", "$(cat secret)", "\"my tool\" x", "API_KEY=\"my secret word\" curl x", "KEY='a b c' curl",
                        "TOKEN=$(cat my file) curl", "KEY=a\\ b curl", "cd x && KEY=\"a b c\" npm test"] { precondition(AgentActivity.programName(command).isEmpty, command) }

        // What the hook sends is what the app reads.
        let events: [[String: Any]] = [
            ["hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": ["command": "swift build"]],
            ["hook_event_name": "PreToolUse", "tool_name": "Read", "tool_input": ["file_path": "/a/b"], "agent_id": "h1"],
            ["hook_event_name": "SubagentStart", "agent_id": "h1", "agent_type": "Explore"],
            ["hook_event_name": "SubagentStop", "agent_id": "h1", "agent_type": ""],
            ["hook_event_name": "PostToolBatch"], ["hook_event_name": "PostToolBatch", "agent_id": "h1"],
            ["hook_event_name": "PostToolUse", "tool_name": "Bash", "tool_input": ["command": "make"]]
        ]
        for event in events {
            let sent = report(event, source: .codex)!
            precondition(sent.session == "codex:s" && AgentReport(message: sent.message) == sent)
        }
        precondition(report(["hook_event_name": "Stop"]) == nil && report(["hook_event_name": "SubagentStart"]) == nil)
        precondition(AgentReport(message: ["event": ["session": "s"]]) == nil, "an approval request is not a step")
        for source in NotchNotice.Source.allCases {
            for event in ["PreToolUse", "SubagentStart", "SubagentStop", source == .codex ? "PostToolUse" : "PostToolBatch"] {
                precondition(HookSetup.events(for: source).contains(event) &&
                             HookSetup.handler(for: source, event: event)["async"] as? Bool == true,
                             "\(source) never waits for \(event)")
            }
        }
    }

    private static func session(_ id: String, started: TimeInterval = 0, state: AgentSession.State = .working) -> AgentSession {
        AgentSession(id: id, source: .claude, state: state, started: Date(timeIntervalSince1970: started),
                     lastEvent: Date(timeIntervalSince1970: started))
    }

    private static func sessions() {
        let read = AgentActivity(kind: .read, object: "a.swift")!, run = AgentActivity(kind: .run, object: "npm test")!
        var agent = session("claude:a")
        agent.apply(.helperStarted(id: "h1", name: "Explore"))
        agent.apply(.helperStarted(id: "h1", name: "Explore"))
        agent.apply(.helperStarted(id: "h2", name: "Plan"))
        agent.apply(.using(read, helper: "h1"))
        agent.apply(.using(run, helper: nil))
        precondition(agent.helpers.map(\.id) == ["h1", "h2"] && agent.helpers[0].activity == read && agent.activity == run,
                     "each step belongs to whoever took it")
        precondition(agent.lastMover == nil)
        agent.apply(.using(AgentActivity(kind: .message, object: "h2")!, helper: "h1"))
        precondition(agent.lastMover == "h1" && agent.helpers[0].activity?.object == "Plan", "a subagent goes by its name, not its ID")
        agent.apply(.using(read, helper: "h1"))
        agent.apply(.using(read, helper: "unknown"))
        agent.apply(.helperStopped(id: "unknown"))
        precondition(agent.helpers.count == 2 && agent.activity == run, "an unknown subagent changes nothing")

        // The turn ends with one still out; h2's end was missed and h3's start was too.
        agent.awaitHelpers(["h1", "h3"])
        precondition(agent.isAwaitingHelpers && agent.activity == nil && agent.helpers.map(\.id) == ["h1", "h3"] &&
                     agent.helpers[0].name == "Explore", "the agent's own list settles who is still out")
        agent.apply(.using(run, helper: "h1"))
        precondition(agent.isAwaitingHelpers, "a subagent's step does not wake its agent")
        agent.apply(.helperStopped(id: "h1"))
        precondition(agent.isAwaitingHelpers && agent.lastMover == nil)
        agent.apply(.helperStopped(id: "h3"))
        precondition(!agent.isAwaitingHelpers && agent.helpers.isEmpty, "the last one back wakes the agent")

        var asking = session("claude:b", state: .askedForApproval)
        asking.apply(.using(run, helper: nil))
        precondition(asking.state == .askedForApproval, "a step beside a request does not answer it")
        asking.apply(.helperStarted(id: "h", name: nil))
        asking.apply(.using(read, helper: "h"))
        asking.hideActivity()
        precondition(asking.activity == nil && asking.helpers.map(\.activity) == [nil])
    }

    private static func places() {
        let crowd = (0..<10).map { session("claude:\($0)", started: Double($0)) }
        func layout(_ sessions: [AgentSession], width: CGFloat = 600) -> TreehouseLayout { TreehouseLayout(sessions: sessions, width: width) }
        func ids(_ layout: TreehouseLayout) -> [String] { layout.places.map { String($0.id.dropFirst(7)) } }

        precondition(ids(layout(crowd.shuffled())) == ["0", "1", "2", "3", "4", "5"] && layout(crowd).hidden == 4,
                     "whoever began first sits first, and the rest are counted")
        precondition([1, 2, 3, 5].map { layout(Array(crowd.prefix($0))).storeys } == [1, 1, 2, 3], "two agents a storey")
        var busy = Array(crowd.prefix(4))
        busy[1].lastEvent = .now
        precondition(layout(busy) == layout(Array(crowd.prefix(4))), "work never moves anyone")
        var asking = crowd
        asking[8] = session("claude:8", started: 8, state: .askedForApproval)
        precondition(ids(layout(asking)) == ["0", "1", "2", "3", "4", "8"], "whoever waits for an answer always has a place")

        // Two fires at most; a third agent with subagents works on a branch.
        var camps = crowd
        for index in 0..<3 { for helper in 0..<6 { camps[index].apply(.helperStarted(id: "h\(helper)", name: nil)) } }
        let full = layout(camps)
        precondition(full.places.filter(\.isCamp).map(\.id) == ["claude:0", "claude:1"] && full.places.count == 8 && full.hidden == 2)
        precondition(full.height > layout(crowd).height, "a fire takes ground")

        // Everyone fits inside the page and beside the trunk, at every width that has a tree.
        for width in stride(from: TreehouseLayout.minimumWidth, through: 900, by: 20) {
            let layout = layout(camps, width: width)
            for place in layout.places {
                let half = TreehouseLayout.animalSize / 2
                let right = place.isCamp ? TreehouseLayout.helperX(place, layout.helpersShown - 1) + TreehouseLayout.helperSize / 2 : place.x + half
                precondition(place.x - half >= 0 && right <= width, "\(width): \(place)")
                precondition(place.isLeft ? right < layout.trunkX - 18 : place.x - half > layout.trunkX + 18, "\(width): \(place)")
                precondition(place.y > TreehouseLayout.animalSize && place.y + 20 <= layout.height, "\(width): \(place)")
            }
        }
    }

    private static func animals() {
        let pets = NotchPetCatalog.load(userDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).pets
        precondition(Set(TreehouseAnimal.all) == Set(pets.map(\.id)), "every animal has its artwork")
        precondition(TreehouseAnimal.pick(for: "boughmate") == TreehouseAnimal.pick(for: "boughmate"))
        var taken: Set<String> = []
        for index in TreehouseAnimal.all.indices { taken.insert(TreehouseAnimal.pick(for: "p\(index)", taken: taken)) }
        precondition(taken.count == TreehouseAnimal.all.count, "no two alike while there are enough")
        precondition(TreehouseAnimal.all.contains(TreehouseAnimal.pick(for: "one more", taken: taken)))
    }

    private static func approvals() {
        let batch = report(["hook_event_name": "PostToolBatch", "tool_calls": []])!.step
        let helperBatch = report(["hook_event_name": "PostToolBatch", "agent_id": "h"])!.step
        var agent = session("claude:a")
        agent.ask(helper: "h", call: "x")
        agent.apply(batch)
        precondition(agent.state == .askedForApproval, "the agent's own results do not answer its subagent's request")
        agent.ask(helper: nil, call: "y")
        agent.apply(helperBatch)
        precondition(agent.state == .askedForApproval, "one of two requests is still open")
        agent.apply(batch)
        precondition(agent.state == .working && agent.askers.isEmpty, "answered in the terminal")

        agent.ask(helper: "h1", call: "x")
        agent.ask(helper: "h2", call: "y")
        agent.answer(asker: "h2")
        precondition(agent.state == .askedForApproval && agent.askers.keys.sorted() == ["h1"],
                     "answering one subagent leaves the other waiting")
        agent.answer(asker: "h1")
        precondition(agent.state == .working)

        // Codex names the call, since others may finish beside it. Only the request gives a reason.
        let asked = AgentApproval.callID(tool: "Bash", input: ["command": "make", "description": "Build"])
        func finished(_ command: String) -> AgentReport.Step {
            report(["hook_event_name": "PostToolUse", "tool_name": "Bash", "tool_input": ["command": command]], source: .codex)!.step
        }
        var codex = session("codex:a")
        codex.ask(helper: nil, call: asked)
        codex.apply(finished("ls"))
        precondition(codex.state == .askedForApproval, "another call's result is not this one's")
        codex.apply(finished("make"))
        precondition(codex.state == .working)

        for event in ["Interrupt", "StopFailure"] {
            let input = try! JSONSerialization.data(withJSONObject: ["hook_event_name": event, "session_id": "s"])
            precondition(HookSetup.events(for: .claude).contains(event) &&
                         NotchNotice.eventInfo(from: .claude, input: input, app: nil)?["kind"] == event,
                         "\(event) ends a Claude Code turn that sends no Stop")
        }
    }

    private static func turnEnds() {
        func helpers(_ tasks: Any?) -> String? {
            var event: [String: Any] = ["hook_event_name": "Stop", "session_id": "s"]
            event["background_tasks"] = tasks
            let info = NotchNotice.eventInfo(from: .claude, input: try! JSONSerialization.data(withJSONObject: event), app: nil)
            precondition(info?["kind"] == "Stop", "a reply is announced whatever its task list holds")
            return info?["helpers"]
        }
        precondition(helpers([["id": "h1", "type": "subagent"], ["id": "x", "type": "shell"], ["id": "h2", "type": "subagent"]]) == "h1,h2",
                     "a dev server left running does not keep the agent on the page")
        precondition(helpers([]) == nil && helpers(nil) == nil && helpers("odd") == nil)

        var notices = NotchNotices()
        let first = NotchNotice(id: "a:1", source: .claude, date: .now, kind: .approval)
        let second = NotchNotice(id: "b:1", source: .claude, date: .now, kind: .approval)
        notices.receive(first)
        notices.receive(second)
        notices.review(session: "claude:a")
        precondition(notices.visible == first && notices.isReviewing && notices.waiting == [second],
                     "picking a row opens its request and keeps the other waiting")
        notices.review(session: "claude:none")
        precondition(notices.visible == first)
    }
}
