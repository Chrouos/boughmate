import Foundation

/// The quest page without a window: what a hook's input becomes, what crosses the socket, how a
/// session follows its subagents and approvals, and where everyone stands.
@main
enum QuestCheck {
    static func main() throws {
        steps()
        sessions()
        places()
        animals()
        levels()
        turnEnds()
        approvals()
        print("Quest checks passed")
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
        func layout(_ sessions: [AgentSession], width: CGFloat = 600) -> QuestLayout { QuestLayout(sessions: sessions, width: width) }
        func ids(_ layout: QuestLayout) -> [String] { layout.places.map { String($0.id.dropFirst(7)) } }

        precondition(ids(layout(crowd.shuffled())) == ["0", "1", "2", "3", "4", "5"] && layout(crowd).hidden == 4,
                     "whoever began first stands first, and the rest are counted")
        for count in 1..<6 {
            precondition(Array(layout(crowd).places.prefix(count)) == layout(Array(crowd.prefix(count))).places, "a newcomer moves nobody")
        }
        var busy = Array(crowd.prefix(4))
        busy[1].lastEvent = .now
        precondition(layout(busy) == layout(Array(crowd.prefix(4))), "work never moves anyone")
        var asking = crowd
        asking[8] = session("claude:8", started: 8, state: .askedForApproval)
        precondition(ids(layout(asking)) == ["0", "1", "2", "3", "4", "8"], "whoever waits for an answer always has a place")

        precondition(CompactAgentButton.shown(busy)?.id == "claude:3" && CompactAgentButton.shown(asking)?.id == "claude:8",
                     "the circle keeps to the last to begin, unless one waits for approval")

        for height in stride(from: CGFloat(16), through: 88, by: 4) {
            for camera in [0, 185] as [CGFloat] {
                let bar = CompactBattleLayout(cameraWidth: camera, height: height)
                precondition(CompactBattleLayout.textWidth(side: (bar.automaticWidth - camera) / 2, height: height) != nil &&
                             CompactBattleLayout.textWidth(side: (bar.minimumWidth - camera) / 2, height: height) == nil,
                             "the collapsed fight has words by default and only the fighters at its narrowest")
            }
            for art in [Foe.slime(0), .bat, .golem, .mushroom, .ghost, .goldSlime, .dragon].map(\.art) {
                let unit = CompactBattleLayout.unit(height: height, rows: art.rows.count, columns: art.width)
                precondition(CGFloat(art.rows.count) * unit <= height && CGFloat(art.width) * unit <= CompactBattleLayout.fightWidth(height: height),
                             "every monster fits a bar \(height) points high")
            }
        }

        // One thinks by the fire while its place in the field stays free.
        let thinking = QuestLayout(sessions: crowd, width: 600, thinking: ["claude:1", "claude:2"])
        precondition(thinking.places.map(\.role) == [.solo, .thinker, .solo, .solo, .solo, .solo])
        precondition(thinking.places.enumerated().allSatisfy { $0.offset == 1 || $0.element == layout(crowd).places[$0.offset] })
        precondition(thinking.places[1].x + QuestLayout.animalSize / 2 < QuestLayout.fire.x)

        // Two parties at most; a third agent with subagents fights on its own.
        var parties = crowd
        for index in 0..<3 { for helper in 0..<6 { parties[index].apply(.helperStarted(id: "h\(helper)", name: nil)) } }
        let full = layout(parties)
        precondition(full.places.filter { $0.role == .party }.map(\.id) == ["claude:0", "claude:1"] && full.places.count == 5 && full.hidden == 5)

        // Everyone fits inside the page, right of the camp and clear of the others in the row.
        // Two parties in front of a lone agent, as when several projects send out subagents.
        var led = Array(crowd.prefix(3))
        for index in 0..<2 { for helper in 0..<4 { led[index].apply(.helperStarted(id: "h\(helper)", name: nil)) } }
        let march = layout(led)
        let helpers = march.places.filter { $0.role == .party }.flatMap { party in (0..<4).map { QuestLayout.helper(party, $0) } }
        let nameBottom = march.places.filter(\.isBack).map { $0.y + 20 }.max()!
        precondition(helpers.allSatisfy { $0.y - QuestLayout.helperSize >= nameBottom }, "nobody in front covers a name behind")
        for party in march.places where party.role == .party {
            let last = (0..<4).map { QuestLayout.helper(party, $0).x + QuestLayout.helperSize / 2 }.max()!
            precondition(party.foeX - 46 >= last, "a boss breathes before the party, not on it")
        }

        for width in stride(from: QuestLayout.minimumWidth, through: 900, by: 20) {
            for sessions in [crowd, parties, Array(parties[1...1]) + Array(crowd[3...])] {
                let layout = layout(sessions, width: width)
                let spans = layout.places.map { place in
                    (row: place.isBack, left: place.x - place.size / 2, right: place.foeX + (place.role == .party ? 26 : place.isBack ? 12 : 16), place: place)
                }
                for span in spans {
                    precondition(span.left >= QuestLayout.campWidth && span.right <= width, "\(width): \(span)")
                    precondition(span.place.y - span.place.size >= QuestLayout.horizon - 6 && span.place.y + 20 <= layout.height, "\(width): \(span)")
                }
                for isBack in [false, true] {
                    let row = spans.filter { $0.row == isBack }.sorted { $0.left < $1.left }
                    for (left, right) in zip(row, row.dropFirst()) {
                        precondition(left.right <= right.left, "\(width): \(left) meets \(right)")
                    }
                }
            }
        }
    }

    private static func levels() {
        precondition([0, 1, 3, 4, 9].map(QuestLevel.level) == [1, 2, 2, 3, 4], "each level takes more turns than the last")
        precondition(QuestLevel.key("boughmate") == QuestLevel.key("boughmate") && !QuestLevel.key("boughmate").contains("bough"))
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9))!
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: monday)! }
        var log = QuestLog()
        precondition(log.shown(at: monday, calendar: calendar) == nil)
        log.record("a", animal: "campFox", from: 1, level: 2, at: monday, calendar: calendar)
        for _ in 0..<2 { log.record("b", animal: "napBear", from: 2, level: 2, at: day(6), calendar: calendar) }
        log.record("a", animal: "campFox", from: 2, level: 3, at: day(2), calendar: calendar)
        log.record("b", animal: "napBear", from: 2, level: 3, at: day(6), calendar: calendar)
        let week = log.shown(at: day(6), calendar: calendar)
        var abroad = calendar
        abroad.timeZone = TimeZone(identifier: "Europe/Paris")!
        precondition(log.shown(at: day(6), calendar: abroad)?.week == week?.week, "a trip abroad keeps the week")
        precondition(week?.isLast == false && week?.week.wins == 5 && week?.week.ranked.map(\.name) == ["b", "a"])
        precondition(week?.week.projects["a"]?.from == 1 && week?.week.projects["a"]?.level == 3, "a week keeps the level it began with")
        precondition(log.shown(at: day(7), calendar: calendar)?.isLast == true, "last week shows until this one has a turn")
        precondition(log.shown(at: day(14), calendar: calendar) == nil, "and is gone the week after")
        log.record("c", animal: "campFox", from: 1, level: 2, at: day(8), calendar: calendar)
        precondition(log.shown(at: day(8), calendar: calendar)?.week.ranked.map(\.name) == ["c"])
        let saved = try! JSONDecoder().decode(QuestLog.self, from: JSONEncoder().encode(log))
        precondition(saved == log)
        precondition((0..<12).compactMap { QuestEvent.roll($0) }.count == QuestEvent.allCases.count)
    }

    private static func animals() {
        let pets = NotchPetCatalog.load(userDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).pets
        precondition(Set(QuestAnimal.all) == Set(pets.map(\.id)), "every animal has its artwork")
        precondition(QuestAnimal.pick(for: "boughmate") == QuestAnimal.pick(for: "boughmate"))
        var taken: Set<String> = []
        for index in QuestAnimal.all.indices { taken.insert(QuestAnimal.pick(for: "p\(index)", taken: taken)) }
        precondition(taken.count == QuestAnimal.all.count, "no two alike while there are enough")
        precondition(QuestAnimal.all.contains(QuestAnimal.pick(for: "one more", taken: taken)))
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
        agent.answer(asker: "h2", call: "y")
        precondition(agent.state == .askedForApproval && agent.askers.keys.sorted() == ["h1"],
                     "answering one subagent leaves the other waiting")
        agent.answer(asker: "h1", call: "x")
        precondition(agent.state == .working)

        // One asker can wait on two calls it made side by side.
        agent.ask(helper: "h1", call: "x")
        agent.ask(helper: "h1", call: "y", besideOpen: true)
        agent.answer(asker: "h1", call: "y")
        precondition(agent.state == .askedForApproval && agent.isWaiting(asker: "h1", call: "x") &&
                     !agent.isWaiting(asker: "h1", call: "y"), "answering one call leaves the asker's other one open")
        agent.ask(helper: "h1", call: "y", besideOpen: true)
        agent.apply(.resolved(helper: "h1", call: nil))
        precondition(agent.state == .working && agent.askers.isEmpty, "a whole batch of results answers every call")

        // The turn ends, and a new one begins, with h1 still out and waiting.
        agent.ask(helper: nil, call: "own")
        agent.ask(helper: "h1", call: "x")
        agent.ask(helper: "h2", call: "y")
        agent.awaitHelpers(["h1"])
        precondition(agent.state == .askedForApproval && Array(agent.askers.keys) == ["h1"],
                     "only a subagent still out keeps its hand up")
        var next = session("claude:a")
        next.takeHelpers(from: agent)
        precondition(next.state == .askedForApproval && next.helpers.map(\.id) == ["h1"] && next.askers == agent.askers)
        next.apply(.helperStopped(id: "h1"))
        precondition(next.state == .working)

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
