import AppKit

/// The quest page without a window: what a hook's input becomes, what crosses the socket, how a
/// session follows its subagents and approvals, where everyone stands, and what a finished turn brings.
@main
enum QuestCheck {
    @MainActor
    static func main() async throws {
        steps()
        sessions()
        places()
        animals()
        levels()
        turnEnds()
        approvals()
        wins()
        winsWithoutAFoe()
        await winsEnd()
        words()
        bed()
        await departures()
        turningPoints()
        effects()
        bestiary()
        pages()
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
            for art in Foe.allCases.map(\.art) {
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
        precondition([0, 1, 2, 3, 4, 8, 9, 15, 16].map(QuestLevel.turnsLeft) == [1, 3, 2, 1, 5, 1, 7, 1, 9],
                     "the turns to the next level count down to 1 and start over at each of 1, 4, 9 and 16")
        for wins in 0...200 {
            precondition(QuestLevel.level(wins: wins + QuestLevel.turnsLeft(wins: wins)) == QuestLevel.level(wins: wins) + 1 &&
                         QuestLevel.level(wins: wins + QuestLevel.turnsLeft(wins: wins) - 1) == QuestLevel.level(wins: wins),
                         "\(wins) wins: exactly that many more turns raise the level, and not one fewer")
        }
        precondition([0, 1, 4, 9].map(QuestLevel.share) == [0, 0, 0, 0] && QuestLevel.share(wins: 3) > QuestLevel.share(wins: 2) &&
                     QuestLevel.share(wins: 3) < 1, "the bar starts empty at each level and is never full")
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

    /// A controller that never opens its panel, fed the events its hooks would send.
    @MainActor
    private struct Quest {
        let controller: NotchController
        let defaults: UserDefaults
        let suite: String

        init(suite: String = "Boughmate.check." + UUID().uuidString, saved: [String: Any] = [:]) {
            self.suite = suite
            defaults = UserDefaults(suiteName: suite)!
            for (key, value) in saved { defaults.set(value, forKey: key) }
            for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
            controller = NotchController(defaults: defaults)
            controller.readHookState = { _ in .installed }
            controller.refreshHookStates()
        }

        func send(_ kind: String, _ session: String, project: String? = nil, helpers: String? = nil) {
            var info = ["kind": kind, "source": "claude", "session": session, "project": project ?? session]
            info["helpers"] = helpers
            controller.handleAgentEvent(info)
        }
        func step(_ session: String, _ step: AgentReport.Step) {
            controller.receiveReport(AgentReport(session: "claude:" + session, step: step))
        }
        func edit(_ session: String) { step(session, .using(AgentActivity(kind: .edit, object: "a.swift")!, helper: nil)) }
        func finish(_ sessions: String...) {
            for session in sessions { send("UserPromptSubmit", session); edit(session) }
            for session in sessions { send("Stop", session) }
        }
        var winners: [String] { controller.wins.map { String($0.id.dropFirst(7)) } }
        func forget() { defaults.removePersistentDomain(forName: suite) }
    }

    @MainActor
    private static func wins() {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        quest.send("UserPromptSubmit", "a")
        quest.edit("a")
        let faced = Foe.pick(for: controller.agentSessions["claude:a"]!)
        quest.send("Stop", "a")
        let win = controller.wins.first!
        precondition(quest.winners == ["a"] && win.foe == faced && controller.bestiary.counts == [faced: 1],
                     "a finished turn beats the monster it faced, once")
        precondition(controller.agentSessions.isEmpty && controller.sleeper == nil, "the winner is on its way to the bed, not in it")
        precondition(controller.showsCompactAgents, "the bar keeps the celebration of the last one at work")
        controller.expireWins(now: win.at.addingTimeInterval(QuestWin.arrives))
        precondition(quest.winners == ["a"])
        controller.expireWins(now: win.ends)
        precondition(controller.wins.isEmpty && controller.sleeper?.id == "claude:a" && !controller.showsCompactAgents)

        for end in ["Interrupt", "StopFailure", "SessionEnd"] {
            quest.send("UserPromptSubmit", "b")
            quest.edit("b")
            quest.send(end, "b")
            precondition(controller.agentSessions.isEmpty && controller.wins.isEmpty && controller.bestiary.counts == [faced: 1] &&
                         controller.finishedTurns(of: "b") == 0, "\(end) is not a win")
        }
        quest.send("Stop", "b")
        precondition(controller.wins.isEmpty, "nor is a reply to a turn that never began")

        // The agent's reply is not its last while a subagent works in the background.
        quest.send("UserPromptSubmit", "c")
        quest.step("c", .helperStarted(id: "h", name: nil))
        quest.send("Stop", "c", helpers: "h")
        precondition(controller.wins.isEmpty && controller.bestiary.count(.dragon) == 0)
        quest.step("c", .helperStopped(id: "h"))
        precondition(!controller.isThinking(controller.agentSessions["claude:c"]!), "it stays before the dragon instead of going back to the fire")
        quest.send("Stop", "c")
        precondition(quest.winners == ["c"] && controller.bestiary.count(.dragon) == 1, "a party's dragon falls to the agent that led it")

        // Finishing together: each has its own time, and only a session's own prompt calls it back.
        controller.expireWins(now: .distantFuture)
        quest.finish("d", "e", "f")
        precondition(quest.winners == ["d", "e", "f"])
        quest.send("UserPromptSubmit", "e")
        precondition(quest.winners == ["d", "f"] && controller.agentSessions["claude:e"] != nil && !controller.restingAgents.contains { $0.id == "claude:e" },
                     "a new prompt sends its animal back to work and leaves the others to celebrate")
        quest.send("PermissionRequest", "d")
        precondition(quest.winners == ["f"] && controller.agentSessions["claude:d"]?.state == .askedForApproval,
                     "a request from someone who celebrates comes at once")
        quest.send("SessionEnd", "f")
        precondition(quest.winners == ["f"] && !controller.restingAgents.contains { $0.id == "claude:f" }, "closing the window does not undo the win")

        // Whoever waits for an answer comes first, in the bar and in a field full of winners.
        let shown = { CompactBattleView.shown(controller.agentSessions.values, wins: controller.wins, thinks: controller.isThinking) }
        precondition(shown()?.session.id == "claude:d" && shown()?.scene == .asking)
        quest.send("Interrupt", "d")
        precondition(shown()?.scene.win?.id == "claude:f", "then the winner")
        controller.expireWins(now: .distantFuture)
        precondition(shown()?.session.id == "claude:e", "then whoever still works")

        let winners = (0..<6).map { session("claude:\($0)", started: Double($0)) }
        let late = session("claude:9", started: 9), asking = session("claude:8", started: 8, state: .askedForApproval)
        let working = Array(winners.dropFirst(2))
        let field = QuestLayout(sessions: working + [late], winners: Array(winners.prefix(2)), width: 600)
        precondition(field.places.map(\.id) == QuestLayout(sessions: winners, width: 600).places.map(\.id) && field.hidden == 1,
                     "nobody moves up while a winner is still on the field, and only those at work are counted")
        let crowded = QuestLayout(sessions: working + [asking], winners: Array(winners.prefix(2)), width: 600)
        precondition(crowded.places.contains { $0.id == asking.id } && working.allSatisfy { agent in crowded.places.contains { $0.id == agent.id } },
                     "a winner makes room for whoever asks, before anyone at work does")
    }

    /// A question answered without a tool never left the campfire, so there was no monster to beat.
    @MainActor
    private static func winsWithoutAFoe() {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        quest.send("UserPromptSubmit", "a")
        precondition(controller.foe(of: controller.agentSessions["claude:a"]!) == nil, "nothing stands before one who thinks")
        quest.send("Stop", "a")
        precondition(controller.wins.first?.foe == nil && controller.bestiary.counts.isEmpty, "no monster, so none is counted")
        precondition(controller.finishedTurns(of: "a") == 1 && controller.levelUp?.level == 2 && controller.questLog.shown()?.week.wins == 1,
                     "it is still a finished turn")
        precondition(NotchQuestView.layout(controller).places.map(\.role) == [.thinker], "it celebrates where it sat")
        controller.expireWins(now: .distantFuture)

        // One tool is enough to meet a monster, and so is a turn whose tools nobody can see.
        quest.finish("a")
        precondition(controller.wins.first?.foe != nil && controller.bestiary.counts.values.reduce(0, +) == 1)
        controller.expireWins(now: .distantFuture)
        controller.showsAgentActivity = false
        quest.finish("a")
        precondition(controller.wins.first?.foe != nil && controller.bestiary.counts.values.reduce(0, +) == 2, "hidden steps are shown fighting")
        controller.expireWins(now: .distantFuture)
        controller.showsAgentActivity = true
        controller.readHookState = { _ in .outdated }
        controller.refreshHookStates()
        quest.send("UserPromptSubmit", "a")
        quest.send("Stop", "a")
        precondition(controller.wins.first?.foe != nil && controller.bestiary.counts.values.reduce(0, +) == 3, "and so are old hooks")
    }

    /// Nobody has to ask: celebrations end by themselves, together, so none moves another's place.
    @MainActor
    private static func winsEnd() async {
        let quest = Quest(saved: ["quest.wins": [QuestLevel.key("b"): 1]]), controller = quest.controller
        defer { quest.forget() }
        // Every change is noted, so a slow machine cannot miss a moment with only one left.
        var changes: [(wins: [QuestWin], at: Date)] = []
        let watch = controller.$wins.sink { changes.append(($0, .now)) }
        defer { watch.cancel() }
        quest.finish("a")
        let first = controller.wins[0]
        try? await Task.sleep(for: .seconds(0.6))
        quest.finish("b")
        let second = controller.wins[1]
        while !controller.wins.isEmpty, Date.now < second.ends.addingTimeInterval(20) { try? await Task.sleep(for: .milliseconds(50)) }
        // The first gained a level and celebrates longer, so the last to finish is not the last to end.
        precondition(first.ends > second.ends)
        let left = changes.drop { $0.wins.count < 2 }.dropFirst()
        precondition(left.map { $0.wins.map(\.id) } == [[]], "both stay until neither celebrates")
        precondition(left.first!.at >= first.ends)
        precondition(controller.wins.isEmpty && controller.sleeper?.id == "claude:b")
    }

    /// Who finished and reached a level is said wherever the picture shows it, and never of someone else.
    @MainActor
    private static func words() {
        let quest = Quest(saved: ["quest.wins": [QuestLevel.key("docs"): 3, QuestLevel.key("web"): 1]]), controller = quest.controller
        defer { quest.forget() }
        controller.settingsLanguage = .traditionalChinese
        let tooltip = { CompactAgentButton.tooltip(controller).components(separatedBy: "\n") }
        let label = { CompactAgentButton.label(controller) }
        quest.send("UserPromptSubmit", "api")
        precondition(tooltip() == ["Claude · api · 工作中"] && label() == "Claude · api · 工作中，打開冒險")
        quest.finish("docs")
        precondition(tooltip() == ["Claude · docs · 做完了 · 升級了 Lv.3", "Claude · api · 工作中"], "whoever finished comes before those at work")
        precondition(label() == "Claude · docs · 做完了 · 升級了 Lv.3 · 1 個工作階段進行中，打開冒險")
        let docs = controller.wins[0], monster = docs.foe!.name
        precondition(controller.describe(docs) == "打敗\(monster) · 升級了 Lv.3 · 再 5 輪升級")
        precondition(controller.describe(docs.session, won: true).contains("做完了") && controller.describe(docs.session, won: true).contains("升級了 Lv.3"))

        // The circle shows the new level, so it names whose it is, not whoever finished after that.
        quest.finish("web")
        precondition(!controller.wins[1].session.leveledUp && label().hasPrefix("Claude · docs · 做完了 · 升級了 Lv.3"))
        precondition(tooltip().prefix(2) == ["Claude · web · 做完了", "Claude · docs · 做完了 · 升級了 Lv.3"])
        precondition(!controller.describe(controller.wins[1]).contains("升級了"))
        // Whoever waits for an answer comes before any celebration.
        quest.send("PermissionRequest", "api")
        precondition(tooltip().first == "Claude · api · 要求批准" && label() == "Claude · api · 要求批准，打開冒險")
        quest.send("Interrupt", "api")
        controller.expireWins(now: .distantFuture)
        quest.send("UserPromptSubmit", "web")
        quest.send("Stop", "web")
        precondition(controller.describe(controller.wins[0]).hasPrefix("做完了 · Lv."), "no monster, nothing beaten")

        // Beside a new level, a card on the page's own width has room for the turns to the next one in every
        // language: a third of the page without its margins, the animal and the padding.
        let room = (NotchQuestView.width - 32 - 16) / 3 - 20 - 36, gap: CGFloat = 6
        func measured(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)]).width }
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            let note = controller.levelProgress(of: "docs", isShort: true)!
            precondition(note.contains("5") && measured("Lv.1 → 3") + gap + measured(note) <= room, "\(note) does not fit")
        }
    }

    /// One bed, one owner at a time: whoever came home last. The level over the tent is the owner's.
    @MainActor
    private static func bed() {
        let start = Date.now
        func win(_ id: String, _ seconds: TimeInterval, closed: TimeInterval? = nil) -> QuestWin {
            QuestWin(session: session(id), foe: .blueSlime, at: start.addingTimeInterval(seconds), closed: closed.map(start.addingTimeInterval))
        }
        func holders(_ bed: QuestBed, _ seconds: [TimeInterval]) -> [String?] { seconds.map { bed.holder(at: start.addingTimeInterval($0))?.id } }
        let home = QuestWin.arrives

        let a = win("a", 0), b = win("b", 1), both = QuestBed(rested: session("r"), wins: [a, b])
        precondition(holders(both, [-9, 0, home - 0.01, home, home + 0.99, home + 1, 99]) == ["r", "r", "r", "a", "a", "b", "b"],
                     "each keeps the bed until the next one is there")
        precondition(both.goesIn(a) == b.home && both.goesIn(b) == .distantFuture, "then it goes in, and the last one stays")
        precondition(holders(QuestBed(rested: nil, wins: [a]), [0, home]) == [nil, "a"])

        // Whoever closes on the way walks into the tent and leaves the bed as it was.
        let left = win("a", 0, closed: 1.5), passing = QuestBed(rested: session("r"), wins: [left, b])
        precondition(holders(passing, [home, home + 0.99, home + 1]) == ["r", "r", "b"] && passing.goesIn(left) == left.home)
        let late = win("a", 0, closed: 3), rising = QuestBed(rested: nil, wins: [late, b])
        precondition(holders(rising, [2.9, 3.1, home + 1]) == ["a", nil, "b"] && rising.goesIn(late) == late.closed,
                     "closing at the tent gives the bed up at once")

        // The controller knows who slept there and who closed.
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        quest.finish("r")
        controller.expireWins(now: .distantFuture)
        quest.finish("a")
        precondition(controller.sleeper?.id == "claude:r", "the bed is not empty while the next one is still on its way")
        quest.send("SessionEnd", "a")
        precondition(controller.wins.first?.closed != nil && controller.sleeper?.id == "claude:r")
        controller.expireWins(now: .distantFuture)
        precondition(controller.sleeper?.id == "claude:r", "whoever closed is not in it afterwards either")

        // Going in is fading out, no earlier than it has to.
        func hides(_ until: Date) -> [Double] {
            let motion = SpriteMotion.triumph(42, jump: 14, from: .fire, until: until, win: a)
            guard let fade = motion.tracks.first(where: { $0.path == "opacity" }) else { return [] }
            return zip(fade.times, fade.values).filter { $0.1 == 0 }.map { $0.0 * motion.duration }
        }
        precondition(hides(.distantFuture).isEmpty)
        precondition(hides(b.home).allSatisfy { $0 >= home + 1 } && !hides(b.home).isEmpty, "a winner is in sight until the next one is there")
    }

    /// An animal walks into the field from where it is, and only if it is not there already.
    @MainActor
    private static func departures() async {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        let left = { (id: String) in controller.agentSessions["claude:" + id]?.departure }
        quest.send("UserPromptSubmit", "a")
        let first = left("a")
        precondition(first?.from == .tent)
        quest.send("UserPromptSubmit", "b")
        quest.edit("b")
        precondition(left("b")?.from == .tent, "the seat by the fire was taken, so it went straight to the field")
        precondition(NotchQuestView.layout(controller).places.first { $0.id == "claude:a" }?.role == .thinker)
        // It takes a moment to sit down.
        let seat = controller.agentSessions["claude:a"]!.walk(to: .fire)!
        try? await Task.sleep(for: .seconds(seat.ends.timeIntervalSinceNow + 0.01))
        quest.edit("a")
        let second = left("a")
        precondition(second?.from == .fire && second!.at >= first!.at, "whoever thought by the fire leaves from there")
        quest.edit("a")
        precondition(left("a") == second, "the next step does not start the walk again")
        quest.send("UserPromptSubmit", "a")
        let role = { (id: String) in NotchQuestView.layout(controller).places.first { $0.id == "claude:" + id }?.role }
        precondition(left("a") == nil && role("a") == .solo, "a prompt to one already in the field does not take it back to the camp")

        // Still celebrating: it stays where it is, whether it thinks first or not.
        quest.edit("a")
        quest.send("Stop", "a")
        quest.send("UserPromptSubmit", "a")
        precondition(controller.wins.isEmpty && left("a") == nil && role("a") == .solo, "a prompt before it turns for home keeps it in the field")
        precondition(controller.foe(of: controller.agentSessions["claude:a"]!) == nil, "where it thinks without a monster")
        quest.edit("a")
        precondition(left("a") == nil && controller.foe(of: controller.agentSessions["claude:a"]!) != nil, "until its first tool")

        // On its way home it turns around where it got to. A slow machine may find it home.
        quest.send("Stop", "a")
        let win = controller.wins[0], place = NotchQuestView.layout(controller).places.first { $0.id == win.id }!
        try? await Task.sleep(for: .seconds(win.turns.timeIntervalSinceNow + 0.5))
        quest.send("UserPromptSubmit", "a")
        let back = left("a")!
        precondition(back.from != place.spot && (back.from == .tent) == (back.at >= win.home), "it continues from the road")
        quest.send("Interrupt", "a")
        quest.send("UserPromptSubmit", "a")
        precondition(left("a")?.from == .tent, "after its turn it was home")

        // The way home, and the way out again.
        let field = QuestSpot(point: CGPoint(x: 438, y: 111), size: 40)
        func isClose(_ part: Double, _ x: CGFloat, _ size: CGFloat) -> Bool {
            let spot = win.spot(from: field, at: win.turns.addingTimeInterval(part * (QuestWin.arrives - QuestWin.leaves)))!
            return abs(spot.point.x - x) < 0.01 && abs(spot.size - size) < 0.01
        }
        precondition(win.spot(from: field, at: win.at) == nil && win.spot(from: field, at: win.home) == .tent && win.spot(from: field, at: .distantFuture) == .tent)
        precondition(isClose(0.001, 437.6, 39.99) && isClose(0.5, 238, 35))
        let walk = QuestWalk(from: .tent, to: field, start: win.at)
        precondition(walk.spot(at: walk.start) == .tent && walk.spot(at: walk.ends) == field)
        let growth = SpriteMotion.arrive(walk).tracks.first { $0.path == "transform.scale" }!.values
        precondition(growth.first == QuestSpot.tent.size / field.size && growth.last == 1, "it leaves the tent as small as it slept there and grows on the way")
    }

    /// Names, shadows and the bed change hands at these moments only, and nothing is drawn in between.
    @MainActor
    private static func turningPoints() {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        func points(moves: Bool = true) -> [Date] { NotchQuestView.turningPoints(controller, NotchQuestView.layout(controller), moves: moves) }
        precondition(points() == [.distantPast, .distantFuture], "an empty field waits for nobody")
        quest.send("UserPromptSubmit", "a")
        quest.finish("b")
        let win = controller.wins[0], place = NotchQuestView.layout(controller).places.first { $0.id == "claude:a" }!
        let walk = controller.agentSessions["claude:a"]!.walk(to: place.spot)!
        precondition(points() == [.distantPast] + [walk.ends, win.turns, win.home].sorted() + [.distantFuture])
        precondition(points(moves: false) == [.distantPast, .distantFuture], "still pictures are complete from the start")
        // Whoever asks stands in its place at once, so its name and its question do too.
        quest.send("PermissionRequest", "a")
        precondition(controller.agentSessions["claude:a"]!.walk(to: place.spot) == nil)

        // Shadows leave with whoever casts them.
        let shadow = SpriteMotion.shadow(from: place.spot, win: win), foe = SpriteMotion.shadowFades(win: win)
        func opacity(_ motion: SpriteMotion, _ seconds: TimeInterval) -> Double {
            let track = motion.tracks.first { $0.path == "opacity" }!, now = seconds / motion.duration
            let next = track.times.firstIndex { $0 >= now }!
            guard next > 0 else { return track.values[0] }
            let from = track.times[next - 1], share = (now - from) / (track.times[next] - from)
            return track.values[next - 1] + (track.values[next] - track.values[next - 1]) * share
        }
        precondition(opacity(shadow, 0) == 1 && opacity(shadow, QuestWin.leaves) == 1 && opacity(shadow, QuestWin.arrives) < 0.01)
        precondition(opacity(foe, 0) == 1 && opacity(foe, 0.3) == 1 && opacity(foe, 1) == 0, "the monster's stays until it has fallen")
    }

    /// A layer shows as drawn wherever no motion covers it, such as the wait for the beat after a walk.
    /// That is right for an animal, but a spark would hang in the air.
    @MainActor
    private static func effects() {
        func atRest(isEffect: Bool) -> Float? {
            let view = MovingLayerView()
            view.update(key: 0, motion: .burst, entrance: nil, isEffect: isEffect) { _, _ in nil }
            return view.layer?.sublayers?.first?.opacity
        }
        precondition(atRest(isEffect: true) == 0 && atRest(isEffect: false) == 1, "sparks show only while they fly")
    }

    @MainActor
    private static func bestiary() {
        // Saved by a version without a bestiary: levels stay, and nobody claims to know what was beaten.
        let quest = Quest(saved: ["quest.wins": [QuestLevel.key("a"): 3]]), controller = quest.controller
        defer { quest.forget() }
        precondition(controller.bestiary.found == 0 && controller.finishedTurns(of: "a") == 3)
        quest.send("UserPromptSubmit", "a")
        quest.send("UserPromptSubmit", "a2", project: "a")
        precondition(controller.agentSessions["claude:a2"]?.level == 2)
        quest.edit("a")
        quest.send("Stop", "a")
        precondition(controller.levelUp?.level == 3 && controller.agentSessions["claude:a2"]?.level == 3,
                     "a new level is the project's, so another agent at work in it has it too")
        quest.send("UserPromptSubmit", "boss")
        quest.step("boss", .helperStarted(id: "h", name: nil))
        quest.send("Stop", "boss")
        controller.handleAgentEvent(["kind": "UserPromptSubmit", "source": "claude", "session": "nameless"])
        quest.edit("nameless")
        controller.handleAgentEvent(["kind": "Stop", "source": "claude", "session": "nameless"])
        let counts = controller.bestiary.counts
        precondition(counts.values.reduce(0, +) == 3 && counts[.dragon] == 1, "every monster beaten counts one, with a project or without")

        let reopened = Quest(suite: quest.suite).controller
        precondition(reopened.bestiary.counts == counts && reopened.finishedTurns(of: "a") == 4, "the counts outlive the app")
        precondition(quest.defaults.dictionary(forKey: "quest.bestiary")?.values.allSatisfy { $0 is Int } == true, "nothing but counts is saved")
        let odd = QuestBestiary(saved: ["bat": 2, "kraken": 9, "ghost": "many", "golem": 0])
        precondition(odd.counts == [.bat: 2], "what this version does not know is left out")

        // Every kind but the dragon turns up by itself, and the gold slime is the rare one.
        var met: [Foe: Int] = [:]
        for index in 0..<2400 { met[.pick(for: session("claude:\(index)", started: Double(index))), default: 0] += 1 }
        precondition(Set(met.keys) == Set(Foe.allCases).subtracting([.dragon]) && met[.goldSlime]! * 2 < met.filter { $0.key != .goldSlime }.values.min()!)
    }

    /// The resting page keeps its height whether someone celebrates or the monsters line up.
    @MainActor
    private static func pages() {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        for width in [600, 900, 480, 360] as [CGFloat] {
            controller.agentsPageWidth = width
            quest.finish("a", "b", "c", "d")
            let celebrating = NotchQuestView.contentHeight(controller)
            controller.expireWins(now: .distantFuture)
            precondition(NotchQuestView.contentHeight(controller) == celebrating, "\(width) pt: the page does not jump when the celebration ends")
        }

        for width in stride(from: 320, through: 1400, by: 20) {
            guard let shelf = BestiaryLayout(width: CGFloat(width)) else {
                precondition(width < 340, "\(width) pt: room for the bestiary")
                continue
            }
            precondition(shelf.rows.flatMap { $0 } == Foe.allCases, "every kind is there, once")
            for foe in Foe.allCases { precondition(CGFloat(foe.art.width) * shelf.unit <= shelf.cell, "\(width) pt: \(foe) keeps to its cell") }
            let height = BestiaryLayout.titleHeight + CGFloat(shelf.rows.count) * shelf.rowHeight
            precondition(height <= QuestLayout.height - QuestLayout.horizon, "\(width) pt: it stays in the field")
            precondition(CGFloat(shelf.columns) * shelf.cell <= CGFloat(width) - QuestLayout.campWidth, "\(width) pt: and out of the camp")
        }
        precondition(BestiaryLayout(width: 600)?.rows.count == 1 && BestiaryLayout(width: 480)?.rows.count == 2)
    }
}
