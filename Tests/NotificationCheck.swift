import Foundation

@main
enum NotificationCheck {
    static func main() throws {
        let first = NotchNotice(id: "first", source: .codex, date: .now)
        let second = NotchNotice(id: "second", source: .codex, date: .now)
        var notices = NotchNotices()
        notices.receive(first)
        notices.receive(first)
        notices.receive(second)
        precondition(notices.visible == second && notices.unread == nil)
        precondition(!notices.receive(first))
        notices.expire()
        precondition(notices.visible == nil && notices.unread == second)
        notices.reopen()
        precondition(notices.visible == second && notices.unread == nil)
        precondition(notices.waiting == [first])
        notices.open()
        precondition(notices.visible == first && !notices.isReviewing && notices.waiting.isEmpty,
                     "closing a read notice brings up the one waiting behind it")
        notices.dismiss()
        precondition(notices.visible == nil && notices.unread == nil)
        notices.receive(second)
        precondition(notices.visible == nil && notices.unread == nil)
        let approval = NotchNotice(id: second.id, source: .codex, date: .now, kind: .approval)
        var approvals = NotchNotices()
        precondition(approvals.receive(approval))
        approvals.expire()
        precondition(approvals.unread == approval)
        precondition(approvals.receive(second))
        precondition(approvals.unread == nil && approvals.visible == second)
        precondition(!approvals.receive(approval))
        // Codex names an approval by its turn, so a second one in the same turn looks the same. The
        // first was answered in the agent's own window, which no event reports.
        var repeated = NotchNotices()
        precondition(repeated.receive(approval) && !repeated.receive(approval), "one request is not announced twice")
        repeated.expire()
        precondition(repeated.receive(approval) && repeated.visible == approval && repeated.unread == nil,
                     "a later approval in the same turn comes back on show")
        let sameIDFromClaude = NotchNotice(id: second.id, source: .claude, date: .now)
        precondition(approvals.receive(sameIDFromClaude) && approvals.visible == sameIDFromClaude)
        var claude = NotchNotices()
        let claudeReply = NotchNotice(id: "s:1", source: .claude, date: .now)
        precondition(claude.receive(claudeReply) && claude.visible?.title(in: .traditionalChinese) == "Claude 已回覆" &&
                     claude.visible?.title(in: .english) == "Claude replied")
        claude.dismiss()
        precondition(claude.visible == nil && claude.unread == nil)
        var stale = NotchNotices()
        let old = NotchNotice(id: "s:2", source: .claude, date: .now.addingTimeInterval(-61))
        stale.receive(old)
        stale.expire()
        precondition(stale.oldestForgettableDate == old.date)
        stale.forget(arrivedThrough: .now.addingTimeInterval(-120))
        precondition(stale.unread == old)
        stale.forget(arrivedThrough: old.date)
        precondition(stale.unread == nil && stale.oldestForgettableDate == nil)
        stale.receive(NotchNotice(id: "s:3", source: .claude, date: .now.addingTimeInterval(-61)))
        stale.open()
        stale.forget(arrivedThrough: .now.addingTimeInterval(-60))
        precondition(stale.visible != nil && stale.isReviewing && stale.oldestForgettableDate == nil)

        // An approval from one session is not covered by a reply from another.
        var queue = NotchNotices()
        let blocked = NotchNotice(id: "a:1", source: .codex, date: .now.addingTimeInterval(-5), kind: .approval,
                                  project: "api")
        let finished = NotchNotice(id: "b:1", source: .claude, date: .now, project: "web")
        precondition(queue.receive(blocked) && queue.receive(finished))
        precondition(queue.visible == blocked && queue.waiting == [finished])
        queue.expire()
        precondition(queue.unread == blocked && queue.waiting == [finished], "the approval stays the unread notice")
        let laterApproval = NotchNotice(id: "c:1", source: .codex, date: .now, kind: .approval)
        precondition(queue.receive(laterApproval) && queue.visible == laterApproval && queue.unread == nil)
        precondition(queue.waiting == [blocked, finished], "waiting approvals come before replies")
        // A later event from the same session replaces its earlier one, shown or waiting.
        let resolved = NotchNotice(id: "a:2", source: .codex, date: .now)
        precondition(queue.receive(resolved) && queue.waiting == [resolved, finished].sorted { $0.date > $1.date })
        queue.dismiss()
        precondition(queue.visible == resolved && queue.waiting == [finished], "dismissing shows the next notice")
        queue.forget(arrivedThrough: .now.addingTimeInterval(60))
        precondition(queue.current == nil && queue.waiting.isEmpty && queue.oldestForgettableDate == nil)

        // An approval outlives the reply lifetime: the agent is blocked until someone answers.
        var away = NotchNotices()
        let asking = NotchNotice(id: "w:1", source: .claude, date: .now.addingTimeInterval(-600), kind: .approval)
        let done = NotchNotice(id: "x:1", source: .codex, date: .now.addingTimeInterval(-600))
        precondition(away.receive(asking) && away.receive(done))
        away.expire()
        precondition(away.oldestForgettableDate == done.date, "only the reply counts toward the lifetime")
        away.forget(arrivedThrough: .now.addingTimeInterval(-60))
        precondition(away.unread == asking && away.waiting.isEmpty, "the approval is still there after the lifetime")
        precondition(!away.settleApproval(session: "codex:w"), "another source's session settles nothing")
        precondition(away.settleApproval(session: "claude:w") && away.current == nil,
                     "the session's next event settles its approval")
        let firstAsk = NotchNotice(id: "y:1", source: .codex, date: .now, kind: .approval)
        let secondAsk = NotchNotice(id: "z:1", source: .claude, date: .now, kind: .approval)
        precondition(away.receive(firstAsk) && away.receive(secondAsk) && away.waiting == [firstAsk])
        precondition(away.settleApproval(session: "claude:z") && away.visible == firstAsk && away.waiting.isEmpty,
                     "settling the approval on show brings up the next one")

        // A request opened to be answered keeps its place, and what was chosen, until it is closed.
        var opened = NotchNotices()
        let question = NotchNotice(id: "q:1", source: .claude, date: .now, kind: .approval)
        let reply = NotchNotice(id: "r:1", source: .codex, date: .now)
        let command = NotchNotice(id: "c:1", source: .codex, date: .now, kind: .approval)
        opened.receive(question); opened.open()
        precondition(opened.receive(reply, answerable: ["claude:q"]) && opened.receive(command, answerable: ["claude:q"]))
        precondition(opened.visible == question && opened.isReviewing && opened.waiting == [command, reply])
        opened.review(session: "codex:c", answerable: ["claude:q", "codex:c"])
        precondition(opened.visible == command && opened.waiting == [question, reply], "opening another keeps the first waiting")
        opened.dismiss()
        precondition(opened.visible == question)
        // One the notch can only announce does not cover it either.
        precondition(opened.receive(NotchNotice(id: "t:1", source: .claude, date: .now, kind: .approval), answerable: ["claude:q"]))
        opened.showAnswerable(["claude:q"])
        precondition(opened.visible == question && opened.waiting.first?.id == "t:1")
        var covered = NotchNotices()
        covered.receive(question); covered.receive(command); covered.open()
        covered.unopen(session: "codex:c")
        precondition(!covered.isReviewing && covered.settleApproval(session: "codex:c") && covered.visible == question)
        // A reply that took the place of an opened notice does not hide a request the notch can answer.
        covered.receive(NotchNotice(id: "c:2", source: .codex, date: .now, kind: .approval)); covered.open(); covered.receive(reply)
        precondition(covered.visible == reply && covered.waiting == [question])
        covered.showAnswerable(["claude:q"])
        precondition(covered.visible == question && covered.waiting == [reply])
        // A quiet notice leaves the banner of another session open. Once it is to be heard, it comes forward.
        var quiet = NotchNotices()
        let loud = NotchNotice(id: "l:1", source: .codex, date: .now)
        var hushed = NotchNotice(id: "h:1", source: .claude, date: .now)
        hushed.isQuiet = true
        quiet.receive(loud)
        precondition(quiet.receive(hushed) && quiet.visible == loud && quiet.waiting == [hushed])
        precondition(quiet.announce(hushed) && quiet.visible?.id == "h:1" && quiet.visible?.isQuiet == false && quiet.waiting == [loud])
        precondition(!quiet.announce(hushed), "it is heard once")
        hushed = NotchNotice(id: "k:1", source: .claude, date: .now, isQuiet: true)
        quiet.open()
        precondition(quiet.receive(hushed) && quiet.isReviewing && quiet.visible?.id == "h:1", "nor does it close one the person opened")
        // Whoever has a banner to show goes first once there is room.
        var queued = NotchNotices()
        queued.receive(command)
        queued.receive(loud)
        queued.receive(hushed)
        queued.dismiss()
        precondition(queued.visible == loud && queued.waiting == [hushed])
        queued.dismiss()
        precondition(queued.visible == hushed)
        var overlap = NotchNotices()
        overlap.receive(command)
        overlap.receive(question)
        overlap.receive(NotchNotice(id: "o:1", source: .claude, date: .now.addingTimeInterval(1), kind: .approval, isQuiet: true))
        overlap.dismiss()
        precondition(overlap.visible == command, "an approval with a banner goes before a quiet one")
        // It only waits for a banner that is open: after that the approval is on show, as an agent is blocked.
        let silent = NotchNotice(id: "s:1", source: .claude, date: .now, kind: .approval, isQuiet: true)
        var closed = NotchNotices()
        closed.receive(loud)
        closed.expire()
        precondition(closed.receive(silent) && closed.current == silent && closed.waiting == [loud])
        var finishing = NotchNotices()
        finishing.receive(loud)
        precondition(finishing.receive(silent) && finishing.visible == loud)
        finishing.expire()
        precondition(finishing.visible == silent && finishing.waiting == [loud])
        precondition(finishing.announce(silent) && finishing.visible?.isQuiet == false, "heard later, it can still open its banner")
        var bannerless = NotchNotices()
        bannerless.opensBanners = false
        bannerless.receive(loud)
        precondition(bannerless.receive(silent) && bannerless.visible == silent && bannerless.waiting == [loud])
        var interrupted = NotchNotices()
        interrupted.receive(loud)
        interrupted.receive(silent)
        interrupted.opensBanners = false
        precondition(interrupted.visible == silent && interrupted.waiting == [loud], "the panel opened over the banner")
        // A card opens whatever the banner setting says, so a quiet request leaves it be.
        var card = NotchNotices()
        card.opensBanners = false
        card.receive(question)
        precondition(card.receive(silent, answerable: ["claude:q"]) && card.visible == question && card.waiting == [silent])
        // A reply that lined up behind an approval opens its banner once the approval is settled.
        var lined = NotchNotices()
        let bannered = NotchNotice(id: "l:1", source: .codex, date: Date(timeIntervalSince1970: 1))
        let linedUp = NotchNotice(id: "n:1", source: .codex, date: Date(timeIntervalSince1970: 2))
        lined.receive(bannered)
        lined.receive(silent)
        lined.receive(linedUp)
        precondition(lined.visible == bannered && lined.waiting == [silent, linedUp])
        precondition(lined.settleApproval(session: silent.sessionID) && lined.visible == bannered)
        lined.expire()
        precondition(lined.visible == linedUp && lined.waiting == [bannered])
        lined.expire()
        precondition(lined.visible == nil && lined.unread == linedUp, "one that had its banner does not open it again")
        checkQueueRules()
        // An approval still goes first, and a question under way keeps its place.
        var asked = NotchNotices()
        asked.receive(question)
        asked.receive(hushed)
        precondition(asked.announce(hushed) && asked.visible == question && asked.waiting.first?.isQuiet == false)
        let later = NotchNotice(id: "m:1", source: .codex, date: .now, kind: .approval, isQuiet: true)
        asked.receive(later)
        precondition(asked.announce(later, answerable: ["claude:q"], begun: ["claude:q"]) && asked.visible == question)
        // One that opened by itself makes way for the next request, unless its answer has begun.
        var begun = NotchNotices()
        begun.receive(question)
        precondition(begun.receive(command, answerable: ["claude:q"], begun: ["claude:q"]) && begun.visible == question)
        precondition(begun.receive(NotchNotice(id: "u:1", source: .claude, date: .now, kind: .approval), answerable: ["claude:q"]) &&
                     begun.visible?.id == "u:1")

        // The hook names the app the agent runs in; only a well-formed identifier is kept.
        precondition(AgentApp.isValid("com.mitchellh.ghostty") && AgentApp.isValid("com.todesktop.230313mzl4w4u92"))
        precondition(!AgentApp.isValid("") && !AgentApp.isValid("com.example/../x") && !AgentApp.isValid("app id") &&
                     !AgentApp.isValid("com.exämple") && !AgentApp.isValid(String(repeating: "a", count: 200)))
        precondition(AgentApp.launching(parent: { _ in nil }, environment: [:]) == nil, "no parent and no hint finds nothing")
        precondition(AgentApp.launching(parent: { _ in nil }, environment: ["__CFBundleIdentifier": "com.apple.finder"]) ==
                     "com.apple.finder", "tmux falls back to the app that started it, while it runs")
        precondition(AgentApp.launching(parent: { _ in nil },
                                        environment: ["__CFBundleIdentifier": "com.example.not-installed"]) == nil)
        precondition(AgentApp.launching(parent: { _ in nil },
                                        environment: ["__CFBundleIdentifier": "io.github.chrouos.boughmate"]) == nil,
                     "Boughmate never switches to itself")
        precondition(AgentApp.running("com.example.not-installed") == nil && AgentApp.running(nil) == nil)

        // A quota reset is Boughmate's own notice: never taken from a hook, it expires like a reply.
        precondition(NotchNotice.Kind(hookEvent: "BoughmateQuotaReset") == nil && NotchNotice.Kind(hookEvent: "Stop") == .reply)
        var resets = NotchNotices()
        let reset = NotchNotice(id: "quota-claude-300-1:reset", source: .claude, date: .now.addingTimeInterval(-120),
                                kind: .quotaReset, project: "5 小時")
        precondition(resets.receive(reset) && reset.title(in: .traditionalChinese) == "Claude 額度已重設")
        precondition(!resets.receive(reset), "a reset is announced once")
        resets.forget(arrivedThrough: .now.addingTimeInterval(-60))
        precondition(resets.current == nil, "a reset notice goes after the reply lifetime")

        // The sessions list puts approvals first, then the latest event.
        let older = AgentSession(id: "codex:a", source: .codex, project: "api", state: .working,
                                 started: .now.addingTimeInterval(-900), lastEvent: .now.addingTimeInterval(-300))
        let newer = AgentSession(id: "claude:b", source: .claude, project: nil, state: .working,
                                 started: .now, lastEvent: .now)
        let blockedSession = AgentSession(id: "claude:c", source: .claude, project: "web", state: .askedForApproval,
                                          started: .now.addingTimeInterval(-1200), lastEvent: .now.addingTimeInterval(-600))
        precondition(AgentSession.ordered([older, newer, blockedSession]).map(\.id) == ["claude:c", "claude:b", "codex:a"])
        let now = Date.now
        precondition(AgentSession.elapsed(since: now.addingTimeInterval(-20), now: now, language: .traditionalChinese) == "剛剛")
        precondition(AgentSession.elapsed(since: now.addingTimeInterval(-720), now: now, language: .traditionalChinese) == "12 分鐘")
        precondition(AgentSession.elapsed(since: now.addingTimeInterval(-3900), now: now, language: .traditionalChinese) == "1 小時 5 分")
        precondition(AgentSession.elapsed(since: now.addingTimeInterval(-183_600), now: now, language: .traditionalChinese) == "2 天 3 小時")
        var crowd = NotchNotices()
        for index in 0...NotchNotices.waitingLimit + 1 {
            crowd.receive(NotchNotice(id: "s\(index):1", source: .codex, date: .now.addingTimeInterval(Double(index))))
        }
        precondition(crowd.waiting.count == NotchNotices.waitingLimit, "the queue keeps a bounded number of notices")

        precondition(NotchNotice.projectName(fromWorkingDirectory: "/Users/me/Projects/boughmate/") == "boughmate")
        precondition(NotchNotice.projectName(fromWorkingDirectory: NSHomeDirectory()) == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "/") == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "relative/path") == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "/" + String(repeating: "x", count: 200))?.count ==
                     NotchNotice.projectNameLimit)
        for (path, shown) in [("/Users/me/Documents/website/", "Documents/website"), ("/Users/me/website", "~/website"),
                              ("/Users/me", "~"), ("/srv", "/srv"), ("/", nil), ("relative", nil)] {
            precondition(NotchNotice.folderName(fromWorkingDirectory: path, home: "/Users/me") == shown, path)
        }

        let path = "/Applications/Bough's Mate.app/Contents/MacOS/Boughmate"
        precondition(HookSetup.command("--codex-notify", executable: path) ==
                     #"'/Applications/Bough'\''s Mate.app/Contents/MacOS/Boughmate' --codex-notify"#)
        for source in NotchNotice.Source.allCases {
            let data = Data(HookSetup.hooks(for: source, executable: path).utf8)
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: [String: [[String: Any]]]]
            let hooks = root?["hooks"]
            precondition(hooks.map { Set($0.keys) } == Set(HookSetup.events(for: source)), "\(source) lists every event")
            let handler = (hooks?["Stop"]?.first?["hooks"] as? [[String: Any]])?.first
            precondition((handler?["command"] as? String)?.hasSuffix(source.flag) == true)
            precondition(hooks?["PermissionRequest"]?.first?["matcher"] as? String == "*")
            // An approval waits for the notch, so the agent waits for the hook; news never holds it up.
            let approval = (hooks?["PermissionRequest"]?.first?["hooks"] as? [[String: Any]])?.first
            precondition(approval?["async"] == nil &&
                         approval?["timeout"] as? Int == AgentApproval.hookTimeout(for: source))
            precondition(source == .codex ? handler?["async"] as? Bool == true : handler?["timeout"] as? Int == 5)
            let end = (hooks?["SessionEnd"]?.first?["hooks"] as? [[String: Any]])?.first
            precondition(end?["async"] == nil && end?["timeout"] as? Int == 5, "\(source) ends a session in step")
        }
        let statusLine = try? JSONSerialization.jsonObject(with: Data(HookSetup.claudeStatusLine(executable: path).utf8))
        precondition(((statusLine as? [String: [String: String]])?["statusLine"]?["command"])?.hasSuffix(ClaudeUsage.flag) == true)

        // Writing the hooks keeps the rest of the file, never duplicates them, and follows a moved app.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = folder.appendingPathComponent(".claude/settings.json")
        try? FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#.utf8)
            .write(to: settings)
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: path) == .notInstalled)
        for _ in 0..<2 { try? HookSetup.installHooks(for: .claude, file: settings, executable: path) }
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: path) == .installed)
        let written = (try? JSONSerialization.jsonObject(with: Data(contentsOf: settings))) as? [String: Any]
        let stopHandlers = ((written?["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])?
            .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
        precondition(written?["model"] as? String == "opus" && stopHandlers?.count == 2 &&
                     stopHandlers?.first == "say done", "other settings and hooks stay, Boughmate's appear once")
        precondition(FileManager.default.fileExists(atPath: settings.path + ".boughmate-backup"))
        let backup = settings.appendingPathExtension("boughmate-backup")
        let originalBackup = try Data(contentsOf: backup)
        try Data(#"{"model":"newer"}"#.utf8).write(to: settings)
        try HookSetup.installHooks(for: .claude, file: settings, executable: path)
        let retainedBackup = try Data(contentsOf: backup)
        precondition(retainedBackup == originalBackup, "reinstalling hooks preserves the original pre-install backup")
        precondition(HookSetup.waitsForApproval(source: .claude, file: settings), "the written approval hook waits")

        // Settings kept in a dotfiles folder are linked, and stay linked and private.
        let dotfile = folder.appendingPathComponent("dotfiles.json")
        let original = Data(#"{"model":"opus"}"#.utf8)
        try original.write(to: dotfile)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dotfile.path)
        let linked = folder.appendingPathComponent("linked.json")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: dotfile)
        try HookSetup.installHooks(for: .claude, file: linked, executable: path)
        precondition((try? FileManager.default.destinationOfSymbolicLink(atPath: linked.path)) != nil,
                     "writing hooks keeps the link")
        precondition(HookSetup.hookState(for: .claude, file: dotfile, executable: path) == .installed,
                     "the hooks land in the file the link points to")
        let mode = try FileManager.default.attributesOfItem(atPath: dotfile.path)[.posixPermissions] as? Int
        precondition(mode == 0o600, "a private file stays private")
        let linkedBackup = try Data(contentsOf: linked.appendingPathExtension("boughmate-backup"))
        precondition(linkedBackup == original, "the backup holds what the file said before, not another link to it")

        // The card offers buttons only when the agent waits for them.
        let codexHooks = folder.appendingPathComponent(".codex/hooks.json")
        try? FileManager.default.createDirectory(at: codexHooks.deletingLastPathComponent(), withIntermediateDirectories: true)
        func waits(_ handlers: [[String: Any]]) -> Bool {
            let root = ["hooks": ["PermissionRequest": [["matcher": "*", "hooks": handlers]]]]
            try? JSONSerialization.data(withJSONObject: root).write(to: codexHooks)
            return HookSetup.waitsForApproval(source: .codex, file: codexHooks)
        }
        let approvalHook = HookSetup.handler(for: .codex, event: "PermissionRequest", executable: path)
        func with(_ change: [String: Any]) -> [String: Any] { approvalHook.merging(change) { $1 } }
        precondition(waits([approvalHook]), "the written approval hook waits")
        precondition(waits([approvalHook.filter { $0.key != "timeout" }]), "no timeout means the agent's long default")
        precondition(!waits([with(["async": true])]), "a hook in the background cannot answer")
        precondition(!waits([with(["timeout": 5])]), "a hook cut off early cannot answer")
        precondition(!waits([approvalHook, HookSetup.handler(for: .codex, event: "Stop", executable: path)]),
                     "a leftover background copy means the agent may never hear the answer")
        precondition(!waits([["type": "command", "command": "say hi"]]), "only Boughmate's hook counts")

        let moved = "/Applications/Boughmate.app/Contents/MacOS/Boughmate"
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: moved) == .outdated)
        try? HookSetup.installHooks(for: .claude, file: settings, executable: moved)
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: moved) == .installed &&
                     HookSetup.hookState(for: .claude, file: settings, executable: path) == .outdated)
        let renamed = "/Applications/Bough's Mate.app/Contents/MacOS/Boughmate"
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: renamed) == .outdated,
                     "legacy command is recognized when the app path contains an apostrophe")
        try HookSetup.installHooks(for: .claude, file: settings, executable: renamed)
        precondition(HookSetup.hookState(for: .claude, file: settings, executable: renamed) == .installed)

        precondition(HookSetup.statusLineState(file: settings, executable: moved) == .notInstalled)
        try? HookSetup.installStatusLine(file: settings, executable: moved)
        precondition(HookSetup.statusLineState(file: settings, executable: moved) == .installed)
        precondition(HookSetup.chainedStatusLine(file: settings) == nil)

        // A status line the person already had keeps running after Boughmate, quoted intact.
        let custom = folder.appendingPathComponent("custom.json")
        let own = #"git branch --show-current | sed 's/^/on /'"#
        let ownSetting: [String: Any] = ["statusLine": ["type": "command", "command": own, "padding": 2]]
        try JSONSerialization.data(withJSONObject: ownSetting).write(to: custom)
        for _ in 0..<2 { try HookSetup.installStatusLine(file: custom, executable: path) }
        precondition(HookSetup.statusLineState(file: custom, executable: path) == .installed)
        precondition(HookSetup.chainedStatusLine(file: custom) == own, "installing twice wraps the status line once")
        let chainedLine = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: custom))) as? [String: Any])?["statusLine"]
            as? [String: Any]
        precondition(chainedLine?["command"] as? String == HookSetup.statusLineCommand(chaining: own, executable: path))
        precondition(chainedLine?["padding"] as? Int == 2, "the status line's other settings stay")
        precondition(HookSetup.statusLineState(file: custom, executable: moved) == .outdated)
        try HookSetup.installStatusLine(file: custom, executable: moved)
        precondition(HookSetup.statusLineState(file: custom, executable: moved) == .installed &&
                     HookSetup.chainedStatusLine(file: custom) == own, "a moved app keeps the chained status line")
        try HookSetup.restoreStatusLine(file: custom)
        let restored = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: custom))) as? [String: Any])?["statusLine"]
            as? [String: Any]
        precondition(restored?["command"] as? String == own && restored?["padding"] as? Int == 2 &&
                     HookSetup.statusLineState(file: custom, executable: moved) == .notInstalled)
        // A moved app takes its hooks and status line along, but only when the copy they named is gone.
        let gone = "/Volumes/Old/Boughmate.app/Contents/MacOS/Boughmate"
        let repaired = folder.appendingPathComponent("repaired.json")
        try HookSetup.installHooks(for: .claude, file: repaired, executable: gone)
        try HookSetup.installStatusLine(file: repaired, executable: gone)
        precondition(!HookSetup.repairMovedHooks(for: .claude, file: repaired, executable: moved) { _ in true },
                     "a copy that still exists keeps its hooks")
        precondition(HookSetup.repairMovedHooks(for: .claude, file: repaired, executable: moved) { _ in false })
        precondition(HookSetup.hookState(for: .claude, file: repaired, executable: moved) == .installed)
        precondition(!HookSetup.repairMovedStatusLine(file: repaired, executable: moved) { _ in true })
        precondition(HookSetup.repairMovedStatusLine(file: repaired, executable: moved) { _ in false })
        precondition(HookSetup.statusLineState(file: repaired, executable: moved) == .installed)
        precondition(!HookSetup.repairMovedHooks(for: .claude, file: repaired, executable: moved) { _ in false },
                     "hooks already pointing here are left alone")
        let translocated = "/private/var/folders/x/AppTranslocation/ABC/d/Boughmate.app/Contents/MacOS/Boughmate"
        precondition(!HookSetup.repairMovedHooks(for: .claude, file: repaired, executable: translocated) { _ in false })
        do {
            try HookSetup.installHooks(for: .codex, file: repaired, executable: translocated)
            preconditionFailure("a temporary copy is never written into the settings")
        } catch {
            precondition(error as? HookSetup.InstallError == .translocated)
        }

        let odd = folder.appendingPathComponent("odd.json")
        try Data(#"{"statusLine":"my-line"}"#.utf8).write(to: odd)
        do {
            try HookSetup.installStatusLine(file: odd, executable: moved)
            preconditionFailure("a status line that is not a command is left alone")
        } catch {
            precondition(error as? HookSetup.InstallError == .statusLineTaken)
        }
        let broken = folder.appendingPathComponent("broken.json")
        try? Data("{ not json".utf8).write(to: broken)
        do {
            try HookSetup.installHooks(for: .codex, file: broken, executable: moved)
            preconditionFailure("an unreadable file is left alone")
        } catch {
            precondition(error as? HookSetup.InstallError == .unreadable &&
                         (try? String(contentsOf: broken, encoding: .utf8)) == "{ not json")
        }
        // Hooks an earlier version wrote, bare and quoted side by side, and the approval still in
        // the background: brought up to date in place, each event once.
        let current = "/Users/me/boughmate/.build/Boughmate"
        let legacy = folder.appendingPathComponent("legacy.json")
        var legacyHooks: [String: Any] = [:]
        for event in HookSetup.events(for: .codex) {
            legacyHooks[event] = [
                ["hooks": [["type": "command", "command": "say hi"]]],
                ["hooks": [["type": "command", "command": current + " --codex-notify", "async": true]]],
                ["hooks": [["type": "command", "command": "'\(current)' --codex-notify", "async": true]]],
            ]
        }
        try JSONSerialization.data(withJSONObject: ["hooks": legacyHooks]).write(to: legacy)
        precondition(HookSetup.hookState(for: .codex, file: legacy, executable: current) == .outdated,
                     "a bare command is Boughmate's too, and two of them need tidying")
        precondition(!HookSetup.repairMovedHooks(for: .codex, file: legacy, executable: moved) { _ in true },
                     "another copy that still exists keeps its hooks")
        precondition(HookSetup.repairMovedHooks(for: .codex, file: legacy, executable: current) { _ in true },
                     "this copy brings its own hooks up to date")
        precondition(HookSetup.hookState(for: .codex, file: legacy, executable: current) == .installed)
        let tidied = (try? JSONSerialization.jsonObject(with: Data(contentsOf: legacy))) as? [String: [String: [[String: Any]]]]
        for event in HookSetup.events(for: .codex) {
            let commands = (tidied?["hooks"]?[event] ?? []).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
                .compactMap { $0["command"] as? String }
            precondition(commands == ["say hi", HookSetup.command("--codex-notify", executable: current)],
                         "\(event) keeps other hooks and lists Boughmate once")
        }
        precondition(!HookSetup.repairMovedHooks(for: .codex, file: legacy, executable: current) { _ in true })

        let fresh = folder.appendingPathComponent(".codex/hooks.json")
        try? HookSetup.installHooks(for: .codex, file: fresh, executable: moved)
        precondition(HookSetup.hookState(for: .codex, file: fresh, executable: moved) == .installed,
                     "a missing file and folder are created")
        print("Notification checks passed")
    }

    /// News of every kind in any order, against the rules the queue promises.
    private static func checkQueueRules() {
        var seed: UInt64 = 7
        func roll(_ sides: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(sides))
        }
        for _ in 0..<400 {
            var notices = NotchNotices()
            var answerable: Set<String> = []
            for step in 0..<60 {
                let before = notices
                let shown = ([before.current] + before.waiting).compactMap { $0?.sessionID }
                let holdsQuiet = before.isReviewing || before.hasOwnBanner ||
                    before.visible.map { answerable.contains($0.sessionID) } == true
                var mayLose: Set<String> = before.isReviewing ? Set([before.current?.sessionID].compactMap { $0 }) : []
                switch roll(9) {
                case 0...3:
                    // One on show and eight waiting: with nine sessions there is room for all.
                    let notice = NotchNotice(id: "\(roll(9)):\(step)", source: .claude, date: Date(timeIntervalSince1970: Double(step)),
                                             kind: roll(2) == 0 ? .approval : .reply, isQuiet: roll(2) == 0)
                    answerable.remove(notice.sessionID)
                    notices.receive(notice, answerable: answerable)
                    if notice.isQuiet, holdsQuiet, before.current?.sessionID != notice.sessionID {
                        precondition(notices.visible == before.visible && notices.isReviewing == before.isReviewing,
                                     "a quiet notice closes nothing")
                    }
                    if notice.kind != .approval, !before.isReviewing, before.waiting.first(where: { $0.sessionID != notice.sessionID })?.kind == .approval,
                       before.current?.sessionID != notice.sessionID {
                        precondition(notices.current == before.current, "no other reply goes ahead of a waiting approval")
                    }
                    if notice.kind == .approval, roll(2) == 0 { answerable.insert(notice.sessionID) }
                case 4:
                    notices.expire()
                    if !before.isReviewing, let unread = notices.unread, unread.kind != .approval {
                        precondition(!notices.waiting.contains { !$0.isQuiet && $0.date > unread.date },
                                     "a newer reply that was heard opens its banner")
                    }
                case 5: notices.open()
                case 6: notices.opensBanners.toggle()
                case 7:
                    guard let settled = ([before.current] + before.waiting).compactMap({ $0 }).first(where: { $0.kind == .approval })?.sessionID
                    else { continue }
                    mayLose.insert(settled)
                    answerable.remove(settled)
                    notices.settleApproval(session: settled)
                default:
                    if let quiet = ([before.current] + before.waiting).compactMap({ $0 }).first(where: \.isQuiet) {
                        precondition(notices.announce(quiet, answerable: answerable))
                    } else {
                        mayLose.formUnion([before.current?.sessionID].compactMap { $0 })
                        notices.dismiss()
                    }
                }
                let left = Set(([notices.current] + notices.waiting).compactMap { $0?.sessionID })
                precondition(Set(shown).subtracting(mayLose).isSubset(of: left), "no notice is lost while there is room")
                precondition(notices.current != nil || notices.waiting.isEmpty, "someone is on show while others wait")
                if !notices.isReviewing, !notices.hasOwnBanner, notices.current?.kind != .approval {
                    precondition(!notices.waiting.contains { $0.kind == .approval }, "an approval waits only for a banner")
                }
            }
        }
    }
}
