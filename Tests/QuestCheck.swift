import AppKit
import SwiftUI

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
        times()
        await turnTimes()
        weeks()
        statistics()
        turnEnds()
        approvals()
        wins()
        winsWithoutAFoe()
        await winsEnd()
        words()
        stamina()
        bed()
        await departures()
        turningPoints()
        effects()
        finished()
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
        precondition(activity("TodoWrite", ["todos": []]) == nil)
        precondition(activity("Bash", ["command": "(cd web && npm test)"]) == "執行 Bash" && activity("Read", [:]) == "讀取 Read",
                     "a step that cannot be named still shows that work is under way")

        // Arguments can hold secrets, so a command is only its program and a known subcommand.
        for (command, name) in ["npm test -- --token=abc": "npm test", "cd web && CI=1 npm run build": "npm run",
                                "API_KEY=secret curl -H 'x: y' https://a.b": "curl", "/usr/bin/git status": "git status",
                                "mysql -psecret": "mysql", "echo hunter2": "echo", "git -C /x log": "git", "cd /tmp": "cd",
                                "# Run the tests; all of them\nswift test": "swift test", "cd /tmp/x\nswift build": "swift build",
                                "ROOT=/tmp/x\nswift build": "swift build", "cd \"my app\" && make": "make",
                                "cd web # secret; words\nmake": "make", "cd web\t# secret; words\nmake": "make"] {
            precondition(AgentActivity.programName(command) == name, "\(command) → \(AgentActivity.programName(command))")
        }
        for command in ["", "$(cat secret)", "\"my tool\" x", "API_KEY=\"my secret word\" curl x", "KEY='a b c' curl",
                        "TOKEN=$(cat my file) curl", "KEY=a\\ b curl", "cd x && KEY=\"a b c\" npm test",
                        "cd \"a\nsecret word\" && make", "KEY=\"a\nsecret word\" make", "KEY=a", "# remark",
                        "FILES=(\n  secret\n)\nmake", "files=(a secret b)", "\"/Applications/My App/tool\" --x"] { precondition(AgentActivity.programName(command).isEmpty, command) }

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
        log.record("a", animal: "campFox", from: 1, level: 2, time: TurnTime(), at: monday, calendar: calendar)
        for _ in 0..<2 { log.record("b", animal: "napBear", from: 2, level: 2, time: TurnTime(), at: day(6), calendar: calendar) }
        log.record("a", animal: "campFox", from: 2, level: 3, time: TurnTime(), at: day(2), calendar: calendar)
        log.record("b", animal: "napBear", from: 2, level: 3, time: TurnTime(), at: day(6), calendar: calendar)
        let week = log.shown(at: day(6), calendar: calendar)
        var abroad = calendar
        abroad.timeZone = TimeZone(identifier: "Europe/Paris")!
        precondition(log.shown(at: day(6), calendar: abroad)?.week == week?.week, "a trip abroad keeps the week")
        precondition(week?.isLast == false && week?.week.wins == 5 && week?.week.ranked.map(\.name) == ["b", "a"])
        precondition(week?.week.projects["a"]?.from == 1 && week?.week.projects["a"]?.level == 3, "a week keeps the level it began with")
        precondition(log.shown(at: day(7), calendar: calendar)?.isLast == true, "last week shows until this one has a turn")
        precondition(log.shown(at: day(14), calendar: calendar) == nil, "and is gone the week after")
        log.record("c", animal: "campFox", from: 1, level: 2, time: TurnTime(), at: day(8), calendar: calendar)
        precondition(log.shown(at: day(8), calendar: calendar)?.week.ranked.map(\.name) == ["c"])
        let saved = try! JSONDecoder().decode(QuestLog.self, from: JSONEncoder().encode(log))
        precondition(saved == log)
        precondition((0..<12).compactMap { QuestEvent.roll($0) }.count == QuestEvent.allCases.count)
    }

    /// One turn, with every moment given in seconds from its start.
    private struct Turn {
        private let start = SuspendingClock.now
        var session: AgentSession

        init(_ source: NotchNotice.Source = .claude) {
            session = AgentSession(id: source.rawValue + ":t", source: source, state: .working, started: .now, lastEvent: .now,
                                   meter: TurnMeter(at: start))
        }

        private func at(_ second: Double) -> TurnMeter.Instant { start.advanced(by: .seconds(second)) }
        mutating func ask(_ second: Double, _ call: String = "make", by helper: String? = nil, besideOpen: Bool = false) {
            session.ask(helper: helper, call: call, besideOpen: besideOpen, at: at(second))
        }
        mutating func answerInNotch(_ second: Double, _ call: String = "make", by helper: String? = nil) {
            session.meter.waited(helper ?? "", call, until: at(second))
            session.answer(asker: helper ?? "", call: call, at: at(second))
        }
        mutating func apply(_ second: Double, _ step: AgentReport.Step) { session.apply(step, at: at(second)) }
        mutating func goOn(_ second: Double, by helper: String? = nil) { session.meter.stepped(helper ?? "", at: at(second)) }
        /// Working, waiting and untimed seconds.
        func ends(_ second: Double) -> [Double] {
            let time = session.meter.finished(at: at(second))
            return [time.working, time.waiting, time.untimed]
        }
    }

    /// What of a turn is work, what is waiting, and what nobody can tell.
    private static func times() {
        precondition(Turn().ends(100) == [100, 0, 0])
        var one = Turn()
        one.ask(10)
        precondition(one.ends(35) == [10, 0, 25], "a turn that ends with a request open says nothing of when it was answered")
        one.answerInNotch(40)
        precondition(one.ends(100) == [70, 30, 0], "waiting is not work")
        one.ask(100)
        one.answerInNotch(105)
        precondition(one.ends(110) == [75, 35, 0], "and adds up over the turn")

        // Several open at once count once, whichever is answered first.
        for (first, second) in [("a", "b"), ("b", "a")] {
            var both = Turn()
            both.ask(10, by: "a")
            both.ask(20, by: "b")
            both.answerInNotch(30, by: first)
            both.answerInNotch(50, by: second)
            precondition(both.ends(60) == [20, 40, 0], "\(first) before \(second)")
        }
        var side = Turn()
        side.ask(0, "x")
        side.ask(5, "y", besideOpen: true)
        side.answerInNotch(20, "y")
        side.answerInNotch(30, "x")
        precondition(side.ends(30) == [0, 30, 0], "nor do two calls of one agent count twice")

        // Answered in the agent's window: the result comes after the command has run, for ten minutes here.
        var elsewhere = Turn()
        elsewhere.ask(10)
        elsewhere.apply(620, .resolved(helper: nil, call: nil))
        precondition(elsewhere.ends(700) == [90, 0, 610], "a long command is not a long wait, and a long wait is not work")
        // Beside it one was answered in the notch, so for those seconds someone certainly waited.
        var mixed = Turn()
        mixed.ask(0, by: "a")
        mixed.ask(10, by: "b")
        mixed.answerInNotch(20, by: "b")
        mixed.apply(100, .resolved(helper: "a", call: nil))
        precondition(mixed.ends(100) == [0, 10, 90])

        // Codex takes over after a minute. A refusal there sends nothing; the next step shows it is over.
        var refused = Turn(.codex)
        refused.ask(0, by: "h")
        refused.goOn(9, by: "h")
        refused.goOn(50)
        precondition(refused.ends(50) == [0, 0, 50], "a call made beside the request, or another agent's step, does not answer it")
        refused.goOn(100, by: "h")
        precondition(refused.session.state == .askedForApproval && refused.ends(400) == [300, 0, 100], "its own later step does, and work goes on")
        // The same command asked for again is a new request, not the old one still open.
        refused.ask(400, by: "h")
        refused.answerInNotch(420, by: "h")
        precondition(refused.ends(420) == [300, 20, 100])
        var again = Turn(.codex)
        again.ask(0)
        again.ask(200)
        again.answerInNotch(230)
        precondition(again.ends(230) == [0, 30, 200])

        // A subagent that goes takes its request along; so does the agent's own, once the turn is over.
        var party = Turn()
        party.apply(0, .helperStarted(id: "h", name: nil))
        party.ask(10, by: "h")
        party.apply(40, .helperStopped(id: "h"))
        precondition(party.ends(60) == [30, 0, 30])
    }

    /// The same through the controller, from the events the hooks send to the log.
    @MainActor
    private static func turnTimes() async {
        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        controller.approvalHookWaits = { _ in true }
        controller.claudeNoticesEnabled = true
        controller.codexNoticesEnabled = true
        controller.quietInMeetings = false
        let start = SuspendingClock.now
        var second = 0.0
        controller.turnClock = { start.advanced(by: .seconds(second)) }
        func time(_ project: String) -> [Double]? {
            controller.questLog.shown()?.week.projects[project]?.time.map { [$0.working, $0.waiting, $0.untimed] }
        }

        // The date moves on and the turn's clock stands still, as while the Mac sleeps.
        quest.send("UserPromptSubmit", "sleep")
        second = 5
        try? await Task.sleep(for: .milliseconds(120))
        quest.send("Stop", "sleep")
        precondition(time("sleep") == [5, 0, 0], "sleep is neither work nor waiting")

        second = 0
        quest.send("UserPromptSubmit", "notch")
        second = 20; quest.ask("notch")
        second = 25; quest.edit("notch")
        second = 50; quest.edit("notch")
        second = 80; controller.answerApproval(session: "claude:notch", allow: true)
        second = 100; quest.send("Stop", "notch")
        precondition(time("notch") == [40, 60, 0], "a step while the notch holds the request does not answer it")

        // Only finished turns count, so the times go with the number of turns.
        for end in ["Interrupt", "StopFailure", "SessionEnd"] {
            quest.send("UserPromptSubmit", "notch")
            second += 50
            quest.send(end, "notch")
        }
        precondition(time("notch") == [40, 60, 0] && controller.questLog.shown()?.week.projects["notch"]?.wins == 1)
        second = 0; quest.send("UserPromptSubmit", "notch")
        second = 7; quest.send("Stop", "notch")
        precondition(time("notch") == [47, 60, 0], "a project's turns add up")

        // Answered in the terminal, which only the result tells.
        second = 0; quest.send("UserPromptSubmit", "terminal")
        second = 10; quest.ask("terminal")
        second = 300; quest.step("terminal", .resolved(helper: nil, call: nil))
        second = 310; quest.send("Stop", "terminal")
        precondition(time("terminal") == [20, 0, 290])

        // The terminal has the question too, so leaving the notch says nothing of when it was answered there.
        second = 0; quest.send("UserPromptSubmit", "closed")
        second = 10; quest.ask("closed")
        second = 60; controller.dismissNotice()
        precondition(controller.pendingApprovals.isEmpty)
        second = 100; quest.step("closed", .resolved(helper: nil, call: nil))
        quest.send("Stop", "closed")
        precondition(time("closed") == [10, 0, 90])

        // Boughmate was opened in the middle, and Codex asked first. It waits for the notch until it is let go.
        second = 0; quest.ask("codex", .codex)
        second = 45; controller.approvesInNotch = false
        controller.approvesInNotch = true
        second = 90
        controller.receiveReport(AgentReport(session: "codex:codex", step: .using(AgentActivity(kind: .edit, object: "a")!, helper: nil)))
        second = 200
        controller.handleAgentEvent(["kind": "Stop", "source": "codex", "session": "codex", "project": "codex"])
        precondition(time("codex") == [110, 45, 45], "certain until the hand-over, unknown until the next step")

        // The reply is not the end while a subagent is out, and a new prompt does not start the time anew.
        second = 0; quest.send("UserPromptSubmit", "party")
        quest.step("party", .helperStarted(id: "h", name: nil))
        second = 50; quest.ask("party", agent: "h")
        second = 100; quest.send("Stop", "party", helpers: "h")
        precondition(time("party") == nil)
        second = 200; quest.send("UserPromptSubmit", "party")
        second = 250; controller.answerApproval(session: "claude:party", allow: true)
        second = 300; quest.step("party", .helperStopped(id: "h"))
        second = 400; quest.send("Stop", "party")
        precondition(time("party") == [200, 200, 0] && controller.questLog.shown()?.week.projects["party"]?.wins == 1)

        // A message typed while the agent works belongs to the same turn, which keeps its time and its monster.
        second = 0; quest.send("UserPromptSubmit", "typed")
        quest.edit("typed")
        let foe = controller.foe(of: controller.agentSessions["claude:typed"]!)
        second = 100; quest.ask("typed")
        second = 400; controller.answerApproval(session: "claude:typed", allow: true)
        second = 2400; quest.send("UserPromptSubmit", "typed")
        precondition(foe != nil && controller.foe(of: controller.agentSessions["claude:typed"]!) == foe)
        second = 2460; quest.send("Stop", "typed")
        precondition(time("typed") == [2160, 300, 0] && controller.questLog.shown()?.week.projects["typed"]?.wins == 1)

        // Claude Code wakes the agent with a prompt of its own once the last subagent is back.
        second = 0; quest.send("UserPromptSubmit", "woken")
        quest.step("woken", .helperStarted(id: "h", name: nil))
        second = 60; quest.send("Stop", "woken", helpers: "h")
        second = 1860; quest.step("woken", .helperStopped(id: "h"))
        quest.send("UserPromptSubmit", "woken")
        precondition(controller.foe(of: controller.agentSessions["claude:woken"]!) == .dragon)
        second = 1890; quest.send("Stop", "woken")
        precondition(time("woken") == [1890, 0, 0])

        // From here as the hooks send it, with the name each agent gives its turns.
        func hook(_ kind: String, _ session: String, turn: String?, agent: String? = nil, _ more: [String: Any] = [:], source: NotchNotice.Source = .claude) {
            var input: [String: Any] = ["hook_event_name": kind, "session_id": session, "cwd": "/tmp/" + session]
            input[source == .codex ? "turn_id" : "prompt_id"] = turn
            input["agent_id"] = agent
            let data = try! JSONSerialization.data(withJSONObject: input.merging(more) { $1 })
            if let info = NotchNotice.eventInfo(from: source, input: data, app: nil) {
                controller.handleAgentEvent(info)
            } else if let report = AgentReport(source: source, input: data) {
                controller.receiveReport(AgentReport(message: report.message)!)
            }
        }
        let tool: [String: Any] = ["tool_name": "Edit", "tool_input": ["file_path": "/tmp/a.swift"]]
        func state(_ session: String, _ source: String = "claude") -> AgentSession.State? { controller.agentSessions[source + ":" + session]?.state }

        // Killed in the middle and resumed two hours later: that prompt has another name, so it begins anew.
        second = 0; hook("UserPromptSubmit", "killed", turn: "1"); hook("PreToolUse", "killed", turn: "1", tool)
        second = 7200; hook("UserPromptSubmit", "killed", turn: "2")
        second = 7260; hook("Stop", "killed", turn: "2")
        precondition(time("killed") == [60, 0, 0])

        // Typed while Claude Code writes its last words, it becomes a turn that no prompt event announces.
        second = 0; hook("UserPromptSubmit", "queued", turn: "1")
        second = 5; hook("UserPromptSubmit", "queued", turn: "1")
        second = 20; hook("Stop", "queued", turn: "1")
        hook("PreToolUse", "queued", turn: "1", tool)
        precondition(state("queued") == nil, "a late step of the turn that ended does not bring it back")
        hook("PreToolUse", "queued", turn: "2", tool)
        precondition(state("queued") == .working)
        second = 1220; hook("Stop", "queued", turn: "2")
        precondition(time("queued") == [1220, 0, 0] && controller.questLog.shown()?.week.projects["queued"]?.wins == 2)

        // Someone stops a subagent that waits. Only the prompt that wakes its agent tells.
        second = 0; hook("UserPromptSubmit", "stopped", turn: "1"); hook("SubagentStart", "stopped", turn: "1", agent: "h")
        second = 10; hook("Stop", "stopped", turn: "1", ["background_tasks": [["id": "h", "type": "subagent"]]])
        hook("PermissionRequest", "stopped", turn: nil, agent: "h")
        precondition(state("stopped") == .askedForApproval)
        second = 60; hook("UserPromptSubmit", "stopped", turn: "2", ["prompt": "<task-notification>\n<task-id>h</task-id>\n<status>killed</status>"])
        precondition(state("stopped") == .working)
        second = 100; hook("Stop", "stopped", turn: "2")
        precondition(time("stopped") == [50, 0, 50])

        // After Esc one subagent asks and another comes back. The first still waits.
        hook("UserPromptSubmit", "esc", turn: "1"); hook("Interrupt", "esc", turn: "1")
        hook("PermissionRequest", "esc", turn: nil, agent: "h1")
        hook("SubagentStop", "esc", turn: "1", agent: "h2")
        hook("UserPromptSubmit", "esc", turn: "2", ["prompt": "<task-notification>\n<task-id>h2</task-id>"])
        precondition(state("esc") == .askedForApproval)
        hook("SessionEnd", "esc", turn: "2")

        // A Codex subagent outlives its agent's turn and asks. Once it is back nobody is at work.
        second = 0; hook("UserPromptSubmit", "outlived", turn: "1", source: .codex)
        hook("UserPromptSubmit", "outlived", turn: "sub", agent: "h", source: .codex)
        second = 60; hook("Stop", "outlived", turn: "1", source: .codex)
        hook("PermissionRequest", "outlived", turn: "sub", agent: "h", source: .codex)
        hook("SubagentStop", "outlived", turn: "sub", agent: "h", source: .codex)
        precondition(state("outlived", "codex") == nil)
        second = 7260; hook("UserPromptSubmit", "outlived", turn: "2", source: .codex)
        second = 7270; hook("Stop", "outlived", turn: "2", source: .codex)
        precondition(time("outlived") == [70, 0, 0])

        // Typed before Esc, it runs at once as a turn of its own. No prompt event has its name.
        second = 0; hook("UserPromptSubmit", "redirected", turn: "1"); hook("PreToolUse", "redirected", turn: "1", tool)
        hook("UserPromptSubmit", "redirected", turn: "1"); hook("Interrupt", "redirected", turn: "1")
        hook("PreToolUse", "redirected", turn: "1", tool)
        precondition(state("redirected") == nil)
        hook("PreToolUse", "redirected", turn: "2", tool)
        second = 600; hook("Stop", "redirected", turn: "2")
        precondition(time("redirected") == [600, 0, 0] && controller.questLog.shown()?.week.projects["redirected"]?.wins == 1)

        // A step of the turn before comes after the next prompt.
        second = 0; hook("UserPromptSubmit", "late", turn: "1"); hook("Stop", "late", turn: "1")
        hook("UserPromptSubmit", "late", turn: "2"); hook("PreToolUse", "late", turn: "1", tool)
        second = 50; hook("UserPromptSubmit", "late", turn: "2")
        second = 60; hook("Stop", "late", turn: "2")
        precondition(time("late") == [60, 0, 0])

        // Sent now instead of after the turn, a message gives the turn another name. The next one goes on with that.
        second = 0; hook("UserPromptSubmit", "now", turn: "1"); hook("PreToolUse", "now", turn: "1", tool)
        second = 500; hook("PreToolUse", "now", turn: "2", tool); hook("PreToolUse", "now", turn: "1", tool)
        second = 900; hook("UserPromptSubmit", "now", turn: "2")
        second = 1000; hook("Stop", "now", turn: "2")
        precondition(time("now") == [1000, 0, 0])

        // A Codex subagent's request outlives the reply while the notch holds it. Cancelled in Codex, it is gone
        // with the next prompt.
        second = 0; hook("UserPromptSubmit", "left", turn: "1", source: .codex)
        quest.ask("left", .codex, agent: "h")
        second = 10; hook("Stop", "left", turn: "1", source: .codex)
        precondition(state("left", "codex") == .askedForApproval && controller.pendingApprovals["codex:left"] != nil &&
                     controller.wins.allSatisfy { $0.id != "codex:left" } && controller.questLog.shown()?.week.projects["left"]?.wins == 1)
        precondition(time("left") == [0, 10, 0], "the notch held the request all that time")
        controller.answerApprovalInAgent(controller.notices.current!)
        let before = time("left")!
        second = 7200; hook("UserPromptSubmit", "left", turn: "2", source: .codex)
        precondition(state("left", "codex") == .working)
        second = 7800; hook("Stop", "left", turn: "2", source: .codex)
        precondition(time("left") == [before[0] + 600, before[1], before[2]])

        // A subagent waits in the terminal through a reply and a prompt.
        controller.approvesInNotch = false
        second = 0; quest.send("UserPromptSubmit", "away")
        quest.step("away", .helperStarted(id: "h", name: nil))
        second = 10
        controller.handleAgentEvent(["kind": "PermissionRequest", "source": "claude", "session": "away", "project": "away",
                                     "id": "away:make", "agent": "h", "call": "make"])
        second = 40; quest.send("Stop", "away", helpers: "h")
        second = 50; quest.send("UserPromptSubmit", "away")
        precondition(controller.agentSessions["claude:away"]?.state == .askedForApproval)
        second = 3640; quest.step("away", .resolved(helper: "h", call: nil))
        quest.step("away", .helperStopped(id: "h"))
        second = 3700; quest.send("Stop", "away")
        precondition(time("away") == [70, 0, 3630])
        controller.approvesInNotch = true

        let week = controller.questLog.shown()!.week
        precondition(week.time == week.chart().compactMap(\.time).reduce(TurnTime(), +) && week.chart().filter { $0.time != nil }.map(\.isToday) == [true],
                     "all of it finished today")
        let reopened = Quest(suite: quest.suite).controller
        precondition(reopened.questLog == controller.questLog, "the times outlive the app")
    }

    /// The day and the week a turn finished in, whatever day the week begins with.
    private static func weeks() {
        func date(_ day: Int, _ hour: Int, _ minute: Int, _ calendar: Calendar) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        }
        func work(_ minutes: Double) -> TurnTime { TurnTime(working: minutes * 60) }
        func minutes(_ days: [QuestLog.Day]) -> [Double?] { days.map { $0.time.map { $0.working / 60 } } }
        var monday = Calendar(identifier: .gregorian)
        monday.timeZone = TimeZone(identifier: "Asia/Taipei")!
        monday.firstWeekday = 2
        var sunday = monday
        sunday.firstWeekday = 1

        // Wednesday 23, Saturday 26 to Sunday 27 across midnight, and Monday 28.
        func log(_ calendar: Calendar, through last: Date) -> QuestLog {
            var log = QuestLog()
            for (at, time) in [(date(23, 9, 0, calendar), 30.0), (date(23, 23, 59, calendar), 15), (date(26, 23, 59, calendar), 20),
                               (date(27, 0, 1, calendar), 40), (date(28, 0, 1, calendar), 5)] where at <= last {
                log.record("a", animal: "campFox", from: 1, level: 2, time: work(time), at: at, calendar: calendar)
            }
            return log
        }
        let sundayNight = date(27, 23, 0, monday), first = log(monday, through: sundayNight).shown(at: sundayNight, calendar: monday)!
        precondition(minutes(first.week.chart(at: sundayNight, calendar: monday)) == [nil, nil, 45, nil, nil, 20, 40] && first.week.time == work(105))
        precondition(first.week.chart(at: sundayNight, calendar: monday).map(\.isToday) == [false, false, false, false, false, false, true])
        let other = log(sunday, through: sundayNight).shown(at: sundayNight, calendar: sunday)!
        precondition(minutes(other.week.chart(at: sundayNight, calendar: sunday)) == [40, nil, nil, nil, nil, nil, nil] && other.week.time == work(40),
                     "a week from Sunday begins anew at that midnight")
        precondition(other.week.chart(at: sundayNight, calendar: sunday)[0].isToday)
        for (calendar, names) in [(monday, ["週一", "Mon", "月"]), (sunday, ["週日", "Sun", "日"])] {
            let day = first.week.chart(calendar: calendar)[0]
            precondition([SettingsLanguage.traditionalChinese, .english, .japanese].map { day.name(in: $0, calendar: calendar) } == names)
        }

        // In Santiago this week begins at one o'clock, for summer time skips its midnight.
        var santiago = sunday
        santiago.timeZone = TimeZone(identifier: "America/Santiago")!
        for day in 6...12 {
            let time = santiago.date(from: DateComponents(year: 2026, month: 9, day: day, hour: 0, minute: day == 6 ? 90 : 30))!
            var log = QuestLog()
            log.record("a", animal: "campFox", from: 1, level: 2, time: work(5), at: time, calendar: santiago)
            let chart = log.shown(at: time, calendar: santiago)!.week.chart(at: time, calendar: santiago)
            precondition(chart.map { $0.time != nil } == (6...12).map { $0 == day } && chart.map(\.isToday) == (6...12).map { $0 == day })
        }

        // On Monday last week still shows, with no day of it today, until the new one has a turn.
        let mondayNoon = date(28, 12, 0, monday), last = log(monday, through: sundayNight).shown(at: mondayNoon, calendar: monday)!
        precondition(last.isLast && last.week.time == work(105) && !last.week.chart(at: mondayNoon, calendar: monday).contains { $0.isToday })
        let new = log(monday, through: mondayNoon).shown(at: mondayNoon, calendar: monday)!
        precondition(!new.isLast && new.week.time == work(5) && minutes(new.week.chart(at: mondayNoon, calendar: monday)) == [5, nil, nil, nil, nil, nil, nil])

        // As a version without times saved it: the turns are there and nobody claims to know how long they took.
        let start = monday.dateInterval(of: .weekOfYear, for: mondayNoon)!.start.timeIntervalSinceReferenceDate
        let saved = #"{"latest":{"start":\#(start),"projects":{"a":{"wins":3,"from":1,"level":2,"animal":"campFox"},"b":{"wins":1,"from":1,"level":2,"animal":"napBear"}}}}"#
        var old = try! JSONDecoder().decode(QuestLog.self, from: Data(saved.utf8))
        let before = old.shown(at: mondayNoon, calendar: monday)!.week
        precondition(before.wins == 4 && before.time == nil && before.chart(at: mondayNoon, calendar: monday).allSatisfy { $0.time == nil })
        old.record("a", animal: "campFox", from: 2, level: 3, time: work(12), at: mondayNoon, calendar: monday)
        let after = old.shown(at: mondayNoon, calendar: monday)!.week
        precondition(after.wins == 5 && after.time == work(12) && after.projects["b"]?.time == nil, "the count goes on, and only what was timed has a time")
        precondition(try! JSONDecoder().decode(QuestLog.self, from: JSONEncoder().encode(old)) == old)
    }

    /// How the times read, that they fit the page, and that the panel is as high as the page.
    @MainActor
    private static func statistics() {
        func texts(_ seconds: Double) -> [String] {
            [SettingsLanguage.traditionalChinese, .english, .japanese].map { TurnTime.text(seconds, in: $0) }
        }
        precondition(texts(59) == ["不到 1 分", "under 1 min", "1 分未満"] && texts(60) == ["1 分", "1 min", "1 分"])
        precondition(texts(45 * 60 + 59) == ["45 分", "45 min", "45 分"] && texts(3600) == ["1 小時", "1 h", "1 時間"])
        precondition(texts(3 * 3600 + 20 * 60) == ["3 小時 20 分", "3 h 20 min", "3 時間 20 分"])
        func wait(_ waiting: Double, _ untimed: Double) -> String? { TurnTime(waiting: waiting, untimed: untimed).waitText(in: .traditionalChinese) }
        precondition(wait(0, 0) == nil && wait(1500, 0) == "25 分" && wait(1500, 20) == "25 分")
        precondition(wait(1500, 600) == "至少 25 分" && wait(0, 600) == "時間不明" && wait(0, 5) == "不到 1 分",
                     "what was left out is not passed over")
        let day = QuestLog.Day(id: 0, time: TurnTime(working: 5400, waiting: 300), isToday: true)
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        precondition(day.words(in: .traditionalChinese, calendar: calendar) == "週一 · 今天 · 1 小時 30 分 · 等你批准 5 分")
        precondition(QuestLog.Day(id: 1, time: nil, isToday: false).words(in: .english, calendar: calendar) == "Tue · Nothing recorded")

        // A crowded week, with twenty agents round the clock: at the page's own width nothing is left out.
        for language in SettingsLanguage.allCases {
            let time = TurnTime(working: 3359 * 3600 + 3540, waiting: 167 * 3600 + 3540, untimed: 3600)
            let full = QuestLog.Week(start: .now, days: [0: time, 6: time])
            let stats = QuestStatsView(week: full, time: time, isLast: true, now: .now, language: language)
            let width = NSHostingView(rootView: stats.fixedSize()).fittingSize.width
            precondition(width <= NotchQuestView.width - 32, "\(language): the statistics are \(width) points wide")
        }

        let quest = Quest(), controller = quest.controller
        defer { quest.forget() }
        func height() -> CGFloat {
            NSHostingView(rootView: NotchQuestView(controller: controller).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        }
        precondition(height() == NotchQuestView.contentHeight(controller))
        // The same week as an earlier version saved it, then with the first timed turn.
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: .now)!.start.timeIntervalSinceReferenceDate
        let saved = #"{"latest":{"start":\#(start),"projects":{"old":{"wins":3,"from":1,"level":2,"animal":"campFox"}}}}"#
        let upgraded = Quest(saved: ["quest.log": Data(saved.utf8)]), page = upgraded.controller
        defer { upgraded.forget() }
        func pageHeight() -> CGFloat {
            NSHostingView(rootView: NotchQuestView(controller: page).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        }
        // Once Claude Code was heard from, the page no longer asks about its hooks.
        for kind in ["UserPromptSubmit", "Interrupt"] { upgraded.send(kind, "new") }
        let without = NotchQuestView.contentHeight(page)
        precondition(page.questLog.shown()?.week.wins == 3 && page.questLog.shown()?.week.time == nil && pageHeight() == without, "without times the page is as it was")
        upgraded.finish("new")
        page.expireWins(now: .distantFuture)
        let with = NotchQuestView.contentHeight(page)
        precondition(with == without + 50, "it grows by \(with - without) points")
        for width in [360, 480, 600, 900] as [CGFloat] {
            page.agentsPageWidth = width
            precondition(pageHeight() == NotchQuestView.contentHeight(page), "\(width) pt: the page is \(pageHeight()) and the panel \(NotchQuestView.contentHeight(page))")
        }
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
        var next = agent
        next.goOn()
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
        /// A request the notch holds, with its buttons.
        func ask(_ session: String, _ source: NotchNotice.Source = .claude, agent: String? = nil, call: String = "make") {
            var info = ["kind": "PermissionRequest", "source": source.rawValue, "session": session, "project": session, "id": "\(session):\(call)", "call": call]
            info["agent"] = agent
            controller.receiveApproval(ApprovalServer.Incoming(connection: Int.random(in: 1...1 << 40), info: info,
                                                               request: AgentApproval.Request(tool: "Bash", summary: call), wait: 60))
            precondition(controller.pendingApprovals[source.rawValue + ":" + session] != nil, "the notch holds it")
        }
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
        precondition(quest.winners == ["a"] && win.foe == faced,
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
            precondition(controller.agentSessions.isEmpty && controller.wins.isEmpty &&
                         controller.finishedTurns(of: "b") == 0, "\(end) is not a win")
        }
        quest.send("Stop", "b")
        precondition(controller.wins.isEmpty, "nor is a reply to a turn that never began")

        // The agent's reply is not its last while a subagent works in the background.
        quest.send("UserPromptSubmit", "c")
        quest.step("c", .helperStarted(id: "h", name: nil))
        quest.send("Stop", "c", helpers: "h")
        precondition(controller.wins.isEmpty)
        quest.step("c", .helperStopped(id: "h"))
        precondition(!controller.isThinking(controller.agentSessions["claude:c"]!), "it stays before the dragon instead of going back to the fire")
        quest.send("Stop", "c")
        precondition(quest.winners == ["c"] && controller.wins.last?.foe == .dragon, "a party's dragon falls to the agent that led it")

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
        precondition(controller.wins.first?.foe == nil, "no tool, so no monster")
        precondition(controller.finishedTurns(of: "a") == 1 && controller.levelUp?.level == 2 && controller.questLog.shown()?.week.wins == 1,
                     "it is still a finished turn")
        precondition(NotchQuestView.layout(controller).places.map(\.role) == [.thinker], "it celebrates where it sat")
        controller.expireWins(now: .distantFuture)

        // One tool is enough to meet a monster, and so is a turn whose tools nobody can see.
        quest.finish("a")
        precondition(controller.wins.first?.foe != nil)
        controller.expireWins(now: .distantFuture)
        controller.showsAgentActivity = false
        quest.finish("a")
        precondition(controller.wins.first?.foe != nil, "hidden steps are shown fighting")
        controller.expireWins(now: .distantFuture)
        controller.showsAgentActivity = true
        controller.readHookState = { _ in .outdated }
        controller.refreshHookStates()
        quest.send("UserPromptSubmit", "a")
        quest.send("Stop", "a")
        precondition(controller.wins.first?.foe != nil, "and so are old hooks")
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

    /// Only what Claude Code reports is shown: nothing for Codex, nothing while nobody knows, and nothing once the session closed.
    @MainActor
    private static func stamina() {
        func info(_ json: String) -> [String: String]? { ClaudeUsage.context(in: Data(json.utf8)) }
        precondition(info(#"{"session_id":"api","context_window":{"used_percentage":81.6}}"#) == ["session": "api", "left": "18"])
        precondition(info(#"{"session_id":"api","context_window":{"used_percentage":130}}"#)?["left"] == "0")
        precondition(info(#"{"session_id":"api","context_window":{"used_percentage":null}}"#) == ["session": "api"])
        precondition(info(#"{"session_id":"api"}"#) == nil && info(#"{"context_window":{"used_percentage":5}}"#) == nil && info("x") == nil)

        let quest = Quest(saved: [:]), controller = quest.controller
        defer { quest.forget() }
        controller.settingsLanguage = .traditionalChinese
        quest.send("UserPromptSubmit", "api")
        let words = { controller.describe(controller.agentSessions["claude:api"]!, won: false) }
        precondition(!words().contains("對話空間"))
        controller.noteContext(["session": "api", "left": "18"])
        precondition(words().contains("對話空間剩 18%"))
        controller.noteContext(["session": "api", "left": "400"])
        precondition(controller.contextLeft.isEmpty, "a number that makes no sense is not shown")
        controller.noteContext(["session": "api", "left": "18"])
        controller.noteContext(["session": "api"])
        precondition(controller.contextLeft.isEmpty, "right after it was compacted nobody knows")
        controller.noteContext(["session": "api", "left": "95"])
        quest.send("SessionEnd", "api")
        precondition(controller.contextLeft.isEmpty)
        for index in 0..<100 { controller.noteContext(["session": "gone\(index)", "left": "50"]) }
        precondition(controller.contextLeft.count <= 65)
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
            let time = TurnTime.text(9 * 3600 + 59 * 60, in: language)
            precondition(measured("Lv.1 → 3") + gap + measured(time) <= room, "nor does the project's time, \(time)")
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
        precondition(left("a") == second && role("a") == .solo, "a prompt to one already in the field does not take it back to the camp")

        // Called back in the middle of its celebration, it keeps its place, by the fire or in the field.
        for works in [false, true] {
            let quest = Quest()
            defer { quest.forget() }
            for id in ["a", "b"] {
                quest.send("UserPromptSubmit", id)
                if works { quest.edit(id) }
            }
            let places = { NotchQuestView.layout(quest.controller).places.map { [$0.id, "\($0.x)", "\($0.y)"] } }
            let before = places()
            quest.send("Stop", "a")
            quest.send("UserPromptSubmit", "a")
            precondition(places() == before && quest.controller.agentSessions["claude:a"]?.departure == nil)
        }

        // It thinks by the fire, and stays there when one before it in line is called back on its way home.
        let seatTaken = Quest()
        defer { seatTaken.forget() }
        seatTaken.send("UserPromptSubmit", "a"); seatTaken.edit("a")
        seatTaken.send("UserPromptSubmit", "b")
        seatTaken.send("Stop", "a")
        let turned = seatTaken.controller.wins[0].turns
        try? await Task.sleep(for: .seconds(turned.timeIntervalSinceNow + 0.05))
        seatTaken.send("UserPromptSubmit", "a")
        precondition(NotchQuestView.layout(seatTaken.controller).places.filter { $0.role == .thinker }.map(\.id) == ["claude:b"])

        // On the road when its place changes, because one before it stopped, it goes on from where it is.
        let road = Quest()
        defer { road.forget() }
        for id in ["a", "b", "c"] { road.send("UserPromptSubmit", id); road.edit(id) }
        let old = NotchQuestView.layout(road.controller).places.first { $0.id == "claude:c" }!
        try? await Task.sleep(for: .milliseconds(200))
        road.send("Interrupt", "a")
        let from = road.controller.agentSessions["claude:c"]!.departure!.from
        precondition(from != .tent && from != old.spot && NotchQuestView.layout(road.controller).places.first { $0.id == "claude:c" } != old)

        // One seat by the fire: whoever found it taken stays in the field when it is free again.
        let camp = Quest()
        defer { camp.forget() }
        for id in ["a", "b"] { camp.send("UserPromptSubmit", id) }
        let seated = { NotchQuestView.layout(camp.controller).places.filter { $0.role == .thinker }.map(\.id) }
        precondition(seated() == ["claude:a"])
        camp.edit("a")
        precondition(seated().isEmpty, "the other does not walk back to the fire")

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
        precondition(points().isEmpty, "an empty field waits for nobody")
        quest.send("UserPromptSubmit", "a")
        quest.finish("b")
        let win = controller.wins[0], place = NotchQuestView.layout(controller).places.first { $0.id == "claude:a" }!
        let walk = controller.agentSessions["claude:a"]!.walk(to: place.spot)!
        precondition(points() == [walk.ends, win.turns, win.home].sorted())
        precondition(points(moves: false).isEmpty, "still pictures are complete from the start")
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
    private static func finished() {
        let quest = Quest(saved: ["quest.wins": [QuestLevel.key("a"): 3], "quest.bestiary": ["bat": 2]]), controller = quest.controller
        defer { quest.forget() }
        precondition(quest.defaults.object(forKey: "quest.bestiary") == nil && controller.finishedTurns(of: "a") == 3,
                     "the old count of monsters goes, the levels stay")
        quest.send("UserPromptSubmit", "a")
        quest.send("UserPromptSubmit", "a2", project: "a")
        precondition(controller.agentSessions["claude:a2"]?.level == 2)
        quest.edit("a")
        quest.send("Stop", "a")
        precondition(controller.levelUp?.level == 3 && controller.agentSessions["claude:a2"]?.level == 3,
                     "a new level is the project's, so another agent at work in it has it too")
        quest.send("Interrupt", "a2")
        precondition(Quest(suite: quest.suite).controller.finishedTurns(of: "a") == 4, "the turns outlive the app")

        // Whoever finished can be gone back to until its session or its app closes, or it is long ago.
        let names = { (now: Date) in controller.finishedAgents(now: now).map { String($0.id.dropFirst(7)) } }
        precondition(names(.now).isEmpty, "it celebrates first")
        controller.expireWins(now: .distantFuture)
        quest.finish("b", "c")
        controller.expireWins(now: .distantFuture)
        precondition(names(.now) == ["a", "b", "c"] && controller.sleeper?.id == "claude:c", "the latest is last and has the bed")
        quest.send("SessionEnd", "b")
        precondition(names(.now) == ["a", "c"])
        quest.send("UserPromptSubmit", "c")
        precondition(names(.now) == ["a"], "nor is one at work again")
        quest.send("Interrupt", "c")
        var isOpen = true
        controller.activation = { $0 == "com.example.terminal" && isOpen ? { true } : nil }
        for kind in ["UserPromptSubmit", "Stop"] {
            controller.handleAgentEvent(["kind": kind, "source": "claude", "session": "d", "project": "d", "app": "com.example.terminal"])
        }
        controller.expireWins(now: .distantFuture)
        precondition(names(.now) == ["a", "d"] && controller.finishedAgents().last?.appID == "com.example.terminal")
        isOpen = false
        precondition(names(.now) == ["a"] && controller.sleeper?.id == "claude:a", "its app is closed")
        precondition(names(.now.addingTimeInterval(NotchController.agentSessionTimeout)).isEmpty)

        // Every kind but the dragon turns up by itself, and the gold slime is the rare one.
        var met: [Foe: Int] = [:]
        for index in 0..<2400 { met[.pick(for: session("claude:\(index)", started: Double(index))), default: 0] += 1 }
        precondition(Set(met.keys) == Set(Foe.allCases).subtracting([.dragon]) && met[.goldSlime]! * 2 < met.filter { $0.key != .goldSlime }.values.min()!)
    }

    /// The resting page keeps its height whether someone celebrates or everyone rests.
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
            let width = CGFloat(width), spots = QuestLayout.rests(width: width, count: 7), room = QuestLayout.restRoom(width: width)
            precondition(spots.count <= 3 && !spots.isEmpty, "\(width) pt: with the one in the bed, four at most")
            precondition(room >= 84 && spots.allSatisfy { $0.x - room / 2 >= QuestLayout.campWidth - 0.01 && $0.x + room / 2 <= width },
                         "\(width) pt: they stay out of the camp and on the page")
        }
        precondition(QuestLayout.rests(width: 600, count: 7).count == 3 && QuestLayout.rests(width: 600, count: 1).count == 1)
        precondition(QuestLayout.rests(width: 600, count: -1).isEmpty && QuestLayout.rests(width: 200, count: 3).isEmpty)
    }
}
