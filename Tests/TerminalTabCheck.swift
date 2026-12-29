import AppKit

/// Telling a terminal's tabs apart: what the hook says about the tab, what the terminal is asked, and what
/// the notch does with the answer. Nothing here sends an event to a terminal.
@main
enum TerminalTabCheck {
    @MainActor
    static func main() async {
        checkHook()
        checkQuestions()
        await checkNotices()
        await checkClicks()
        await checkPermission()
        await checkTopics()
        print("Terminal tab checks passed")
    }

    // MARK: The hook

    private static func checkHook() {
        for tty in ["/dev/ttys0", "/dev/ttys002", "/dev/ttys123"] { precondition(TerminalTab.isValid(tty)) }
        for tty in ["", "/dev/ttys", "/dev/tty", "ttys002", "/dev/ttys002\n", "/dev/ttys00a", "/dev/ttys٣", " /dev/ttys002",
                    #"/dev/ttys002" & quit"#, "/dev/ttys1/../x", "/dev/ttys" + String(repeating: "1", count: 40)] {
            precondition(!TerminalTab.isValid(tty), "\(tty) is no terminal")
        }
        let stop = Data(#"{"hook_event_name":"Stop","session_id":"s"}"#.utf8)
        func said(_ tty: String?) -> [String: String]? {
            NotchNotice.eventInfo(from: .claude, input: stop, app: TerminalTab.App.ghostty.rawValue, tty: tty)
        }
        precondition(said("/dev/ttys002")?["tty"] == "/dev/ttys002")
        for tty in [nil, "/dev/ttys002; ls"] {
            let info = said(tty)
            precondition(info?["kind"] == "Stop" && info?["tty"] == nil, "the event goes out without a tab")
        }

        // The hook has no terminal of its own, so its parents are asked, the nearest first.
        let me = getpid(), parents = [me: pid_t(30), 30: 20, 20: 10]
        func found(_ terminals: [pid_t: String]) -> String? {
            AgentApp.tty(parent: { parents[$0] }, device: { terminals[$0] })
        }
        precondition(found([20: "/dev/ttys004", 10: "/dev/ttys009"]) == "/dev/ttys004")
        precondition(found([me: "/dev/ttys001", 20: "/dev/ttys004"]) == "/dev/ttys001")
        precondition(found([:]) == nil && found([20: "/dev/console"]) == nil)
        precondition(AgentApp.tty(parent: { $0 }, device: { _ in nil }) == nil, "the walk ends")

        precondition(TerminalTab(appID: "com.microsoft.VSCode", tty: "/dev/ttys002") == nil)
        precondition(TerminalTab(appID: "com.apple.Terminal", tty: nil) == nil)
        precondition(TerminalTab(appID: "com.apple.Terminal", tty: "/dev/tty") == nil)
    }

    // MARK: The terminal

    private static func list(_ items: [NSAppleEventDescriptor]) -> NSAppleEventDescriptor {
        let list = NSAppleEventDescriptor.list()
        for (index, item) in items.enumerated() { list.insert(item, at: index + 1) }
        return list
    }

    private static func texts(_ texts: String...) -> NSAppleEventDescriptor { list(texts.map(NSAppleEventDescriptor.init(string:))) }

    private static func checkQuestions() {
        func tab(_ app: TerminalTab.App) -> TerminalTab { TerminalTab(appID: app.rawValue, tty: "/dev/ttys002")! }
        for app in TerminalTab.App.allCases {
            precondition(tab(app).isInFront { _ in texts("/dev/ttys001", "/dev/ttys002") }, "a split of the tab on show")
            precondition(!tab(app).isInFront { _ in texts("/dev/ttys001", "/dev/ttys0021") })
            precondition(!tab(app).isInFront { _ in texts() } && !tab(app).isInFront { _ in nil } && !tab(app).show { _ in nil })
        }
        precondition(tab(.terminal).isInFront { _ in NSAppleEventDescriptor(string: "/dev/ttys002") })

        /// Every command sent while a tab is shown, to a terminal that lists `ttys`.
        func sent(_ app: TerminalTab.App, _ ttys: NSAppleEventDescriptor, shown: Bool = true) -> [TerminalTab.Request] {
            var sent: [TerminalTab.Request] = []
            let result = tab(app).show { sent.append($0); return $0.command == "getd" ? ttys : .null() }
            precondition(result == shown)
            return sent
        }
        func commands(_ requests: [TerminalTab.Request]) -> [String] { requests.map { $0.suite + $0.command } }
        /// The places an object stands at, from the window in.
        func places(_ request: TerminalTab.Request) -> [Int32] {
            var places: [Int32] = [], object: NSAppleEventDescriptor? = request.object
            while let current = object, let key = current.forKeyword(0x73656C64) {
                if key.descriptorType == typeSInt32 { places.insert(key.int32Value, at: 0) }
                object = current.forKeyword(0x66726F6D)
            }
            return places
        }

        precondition(commands(sent(.ghostty, texts())) == ["GhstFcus"])
        let windows = list([texts("/dev/ttys007"), texts(), texts("/dev/ttys001", "/dev/ttys002")])
        let terminal = sent(.terminal, windows)
        precondition(commands(terminal) == ["coregetd", "coresetd", "coresetd"] && terminal.map(places) == [[], [3, 2], [3]])
        let iTerm = sent(.iTerm, list([list([texts("/dev/ttys007")]), windows]))
        precondition(commands(iTerm) == ["coregetd", "Itrmslct", "Itrmslct", "Itrmslct"])
        precondition(iTerm.map(places) == [[], [2, 3, 2], [2, 3], [2]])
        precondition(sent(.terminal, list([texts("/dev/ttys007")]), shown: false).count == 1, "a closed tab changes nothing")
        precondition(sent(.iTerm, windows, shown: false).count == 1, "nor does an answer of another shape")
    }

    // MARK: The notch

    private static let ghostty = TerminalTab.App.ghostty.rawValue

    @MainActor
    private final class Notch {
        private let suite = "Boughmate.check." + UUID().uuidString
        let defaults: UserDefaults
        let controller: NotchController
        var heard: [AlertEvent] = []
        var activated: [String] = []
        let asked = Counter()

        init(isOn: Bool = true) {
            defaults = UserDefaults(suiteName: suite)!
            defaults.set(isOn, forKey: "notifications.terminalTabs")
            controller = NotchController(defaults: defaults)
            controller.sounds.isEnabled = false
            controller.claudeNoticesEnabled = true
            controller.automaticNoticeBanner = true
            controller.approvalHookWaits = { _ in true }
            controller.idleTime = { 0 }
            controller.frontAppID = { TerminalTabCheck.ghostty }
            controller.playAlert = { [unowned self] in heard.append($0) }
            controller.activation = { [unowned self] appID in
                appID.map { id in { self.activated.append(id); return true } }
            }
            let asked = asked
            controller.isTabInFront = { _ in asked.add(); return false }
            controller.showTab = { _ in asked.add(); return false }
            controller.readTerminalPermissions = { _ in asked.add(); return [:] }
            controller.askForTerminal = { _ in }
            controller.readTabTitle = { _ in nil }
        }

        func close() { defaults.removePersistentDomain(forName: suite) }

        /// The terminal answers after `delay`.
        func answers(_ isInFront: Bool, after delay: Double = 0.05) {
            let asked = asked
            controller.isTabInFront = { _ in
                asked.add()
                try? await Task.sleep(for: .seconds(delay))
                return isInFront
            }
        }

        func event(_ kind: String, _ session: String, tty: String? = "/dev/ttys002", app: String? = TerminalTabCheck.ghostty) -> [String: String] {
            var info = ["kind": kind, "source": "claude", "session": session, "id": session + ":" + UUID().uuidString]
            info["tty"] = tty
            info["app"] = app
            return info
        }

        func reply(_ session: String, tty: String? = "/dev/ttys002", app: String? = TerminalTabCheck.ghostty) {
            controller.handleAgentEvent(event("Stop", session, tty: tty, app: app))
        }
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.withLock { value } }
        func add() { lock.withLock { value += 1 } }
    }

    /// Waits for what must happen, so a slow machine only makes the check slower.
    @MainActor
    private static func until(_ holds: () -> Bool) async {
        for _ in 0..<300 where !holds() { await pause(0.01) }
        precondition(holds())
    }

    @MainActor
    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    @MainActor
    private static func checkNotices() async {
        let notch = Notch(), controller = notch.controller
        defer { notch.close() }

        // Looking at the tab: the envelope, and nothing more.
        notch.answers(true)
        notch.reply("a")
        precondition(controller.notices.visible?.tty == "/dev/ttys002" && controller.notices.visible?.isQuiet == true && notch.heard.isEmpty,
                     "the notice is in at once, and quiet until the terminal answers")
        await pause(0.8)
        precondition(controller.notices.visible?.isQuiet == true && notch.heard.isEmpty, "it stays quiet on the tab in front")
        controller.dismissNotice()

        // Another tab is in front.
        notch.answers(false)
        notch.reply("a")
        await until { controller.notices.visible?.isQuiet == false && notch.heard == [.reply] }
        await pause(0.5)
        precondition(notch.heard == [.reply], "it is heard once")
        controller.dismissNotice()

        // An answer that comes too late, or not at all, counts as another tab.
        notch.heard = []
        notch.answers(true, after: 0.9)
        notch.reply("a")
        await until { controller.notices.visible?.isQuiet == false && notch.heard == [.reply] }
        await pause(0.7)
        precondition(controller.notices.visible?.isQuiet == false && notch.heard == [.reply], "the late answer changes nothing")
        controller.dismissNotice()

        // The person went to another app before the answer came.
        notch.heard = []
        notch.answers(true, after: 0.1)
        notch.reply("a")
        controller.frontAppID = { "com.example.editor" }
        await until { notch.heard == [.reply] }
        controller.dismissNotice()

        // Another app in front, no tab, a broken one, or a terminal that cannot be asked: heard at once, unasked.
        notch.heard = []
        let before = notch.asked.count
        notch.reply("a")
        controller.frontAppID = { TerminalTabCheck.ghostty }
        notch.reply("b", tty: nil)
        notch.reply("c", tty: "/dev/ttys002; ls")
        controller.frontAppID = { "com.microsoft.VSCode" }
        notch.reply("d", app: "com.microsoft.VSCode")
        // The tab may be in front, but nobody has touched the Mac for a while.
        controller.frontAppID = { TerminalTabCheck.ghostty }
        controller.idleTime = { NotchController.awayTime }
        notch.reply("e")
        controller.idleTime = { 0 }
        precondition(notch.heard.count == 5 && notch.asked.count == before)
        precondition((controller.notices.waiting + [controller.notices.visible!]).allSatisfy { !$0.isQuiet })
        precondition(controller.notices.waiting.first { $0.sessionID == "claude:c" }?.tty == nil)
        while controller.notices.current != nil { controller.dismissNotice() }

        // Gone before the answer.
        controller.frontAppID = { TerminalTabCheck.ghostty }
        notch.heard = []
        notch.answers(false, after: 0.1)
        notch.reply("a")
        controller.dismissNotice()
        await pause(0.7)
        precondition(notch.heard.isEmpty && controller.notices.current == nil)

        // Several at once: each is heard, and the one that waits opens its banner when its turn comes.
        notch.reply("a")
        notch.reply("b")
        await until { notch.heard == [.reply, .reply] && controller.notices.waiting.count == 1 }
        controller.dismissNotice()
        precondition(controller.notices.visible?.isQuiet == false)
        controller.dismissNotice()

        // A request the notch can answer shows its card, without the sound.
        notch.heard = []
        notch.answers(true)
        controller.receiveApproval(ApprovalServer.Incoming(
            connection: 1, info: notch.event("PermissionRequest", "a"), request: AgentApproval.Request(tool: "Bash", summary: "ls"), wait: 60))
        await pause(0.7)
        precondition(controller.visiblePendingApproval != nil && notch.heard.isEmpty)
        controller.previewNotice()
        precondition(controller.notices.waiting.isEmpty && notch.heard.isEmpty, "a sample does not queue behind a card")
        controller.answerApproval(session: "claude:a", allow: true)
        notch.answers(false)
        controller.receiveApproval(ApprovalServer.Incoming(
            connection: 2, info: notch.event("PermissionRequest", "a"), request: AgentApproval.Request(tool: "Bash", summary: "ls"), wait: 60))
        await until { controller.visiblePendingApproval != nil && notch.heard == [.approval] }
        controller.answerApproval(session: "claude:a", allow: true)

        // A meeting keeps it quiet without asking.
        notch.heard = []
        let asked = notch.asked.count
        let call = MeetingLink(url: URL(string: "https://meet.google.com/abc-defg-hij")!, provider: "Google Meet")
        controller.calendarModel.showSample(CalendarAgenda(events: [
            CalendarEvent(id: "call", title: "call", start: .now - 600, end: .now + 1200, meeting: call)
        ]))
        controller.meetingReminderEnabled = true
        precondition(controller.isInMeeting())
        notch.reply("a")
        await pause(0.7)
        precondition(controller.notices.visible?.isQuiet == true && notch.heard.isEmpty && notch.asked.count == asked)
        controller.dismissNotice()

        // Without banners, an approval does not wait for a reply from just before the meeting.
        controller.quietInMeetings = false
        controller.automaticNoticeBanner = false
        notch.reply("a")
        controller.quietInMeetings = true
        controller.handleAgentEvent(notch.event("PermissionRequest", "b"))
        precondition(controller.notices.visible?.sessionID == "claude:b" && controller.notices.visible?.isQuiet == true)
    }

    @MainActor
    private static func checkClicks() async {
        let notch = Notch(), controller = notch.controller
        defer { notch.close() }
        let shown = Counter()

        // A known tab is shown before its app comes forward.
        controller.showTab = { tab in
            precondition(tab.tty == "/dev/ttys002")
            shown.add()
            return true
        }
        controller.handleAgentEvent(notch.event("UserPromptSubmit", "a"))
        let session = controller.agentSessions["claude:a"]
        precondition(session?.tty == "/dev/ttys002")
        precondition(controller.switchToAgent(appID: session?.appID, tty: session?.tty))
        await until { shown.count == 1 && notch.activated == [ghostty] }

        // Resumed in another tab, then from an older hook that does not name one.
        controller.handleAgentEvent(notch.event("UserPromptSubmit", "a", tty: "/dev/ttys005"))
        precondition(controller.agentSessions["claude:a"]?.tty == "/dev/ttys005")
        controller.handleAgentEvent(notch.event("UserPromptSubmit", "a", tty: nil))
        precondition(controller.agentSessions["claude:a"]?.tty == nil && controller.agentSessions["claude:a"]?.appID == ghostty)

        // Without a tab the app comes forward at once, as it does for one the terminal does not find.
        notch.activated = []
        precondition(controller.switchToAgent(appID: ghostty, tty: nil) && notch.activated == [ghostty] && shown.count == 1)
        controller.showTab = { _ in false }
        precondition(controller.switchToAgent(appID: ghostty, tty: "/dev/ttys009"))
        await until { notch.activated == [ghostty, ghostty] }
        precondition(!controller.switchToAgent(appID: nil, tty: "/dev/ttys002"), "an app that is not open is not switched to")

        // Off, nothing is asked of any terminal.
        let off = Notch(isOn: false)
        defer { off.close() }
        off.answers(true)
        off.reply("a")
        precondition(off.heard == [.reply] && off.controller.notices.visible?.isQuiet == false)
        precondition(off.controller.switchToAgent(appID: ghostty, tty: "/dev/ttys002") && off.activated == [ghostty])
        await off.controller.refreshTerminalPermissions(prompting: true)
        await pause(0.1)
        precondition(off.asked.count == 0)
    }

    /// The name an animal has: what its tab is about, once the terminal may be asked.
    @MainActor
    private static func checkTopics() async {
        for (title, topic) in [("✳ Fix the login", "Fix the login"), ("⠂ 動物攻擊外觀異常", "動物攻擊外觀異常"), ("◐ (draft) notes", "(draft) notes"),
                               ("✳ Claude Code", nil), ("site", nil), ("~/site", nil), ("/tmp", nil), ("✳ ", nil), ("", nil)] as [(String, String?)] {
            precondition(TerminalTab.topic(title, project: "Site") == topic, title)
        }
        let ghosttyTab = TerminalTab(appID: ghostty, tty: "/dev/ttys002")!, iTermTab = TerminalTab(appID: TerminalTab.App.iTerm.rawValue, tty: "/dev/ttys002")!
        precondition(ghosttyTab.title { _ in NSAppleEventDescriptor(string: "a") } == "a" && ghosttyTab.title { _ in nil } == nil)
        var answers = [list([list([texts("/dev/ttys002")])]), NSAppleEventDescriptor(string: "b")]
        precondition(iTermTab.title { _ in answers.removeFirst() } == "b")

        // Never chosen: the first click asks macOS once, goes to the tab and learns the names.
        let notch = Notch(), controller = notch.controller
        defer { notch.close() }
        controller.setKnowsTerminalTabs(false)
        notch.defaults.removeObject(forKey: "notifications.terminalTabs")
        let prompts = Counter(), reads = Counter(), shown = Counter()
        controller.askForTerminal = { app in precondition(app == .ghostty); prompts.add() }
        controller.readTabTitle = { _ in reads.add(); return "✳ Fix the login" }
        controller.showTab = { _ in shown.add(); return true }
        controller.handleAgentEvent(notch.event("UserPromptSubmit", "a"))
        await pause(0.05)
        precondition(reads.count == 0 && controller.topics.isEmpty, "nothing is asked before the click")
        precondition(controller.switchToAgent(appID: ghostty, tty: "/dev/ttys002"))
        await until { notch.activated == [ghostty] && controller.topics == ["claude:a": "Fix the login"] }
        precondition(prompts.count == 1 && shown.count == 1 && controller.knowsTerminalTabs)
        precondition(controller.name(of: controller.agentSessions["claude:a"]!) == "Fix the login")

        // The turn's end reads it again, the steps between do not, and it goes with the session.
        let before = reads.count
        controller.receiveReport(AgentReport(session: "claude:a", step: .using(AgentActivity(kind: .edit, object: "a.swift")!, helper: nil)))
        await pause(0.05)
        precondition(reads.count == before)
        controller.readTabTitle = { _ in "Ship it" }
        notch.reply("a")
        await until { controller.topics == ["claude:a": "Ship it"] }
        controller.handleAgentEvent(notch.event("SessionEnd", "a"))
        precondition(controller.topics.isEmpty)
        controller.setKnowsTerminalTabs(false)
        precondition(controller.switchToAgent(appID: ghostty, tty: "/dev/ttys002") && prompts.count == 1 && !controller.knowsTerminalTabs,
                     "turned off, a click does not turn it on again")
    }

    /// Only a click lets macOS ask.
    @MainActor
    private static func checkPermission() async {
        let notch = Notch(isOn: false), controller = notch.controller
        defer { notch.close() }
        precondition(!NotchController(defaults: UserDefaults(suiteName: "Boughmate.check." + UUID().uuidString)!).knowsTerminalTabs,
                     "it is off until someone turns it on")
        let prompts = Counter()
        controller.readTerminalPermissions = { prompting in
            if prompting { prompts.add() }
            return [.ghostty: prompting ? .refused : .notAsked]
        }
        controller.setKnowsTerminalTabs(true)
        await until { prompts.count == 1 && controller.terminalPermissions == [.ghostty: .refused] }
        await controller.refreshTerminalPermissions()
        precondition(prompts.count == 1 && controller.terminalPermissions == [.ghostty: .notAsked])
        precondition(NotchController(defaults: notch.defaults).knowsTerminalTabs && prompts.count == 1, "it is remembered, and opening asks nothing")
        controller.setKnowsTerminalTabs(false)
        precondition(controller.terminalPermissions.isEmpty && !notch.defaults.bool(forKey: "notifications.terminalTabs"))
    }
}
