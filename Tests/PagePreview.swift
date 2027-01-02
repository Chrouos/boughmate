import AppKit
import SwiftUI

/// Renders every expanded page and the collapsed bar's left circles with sample data, for reviewing
/// layout changes: text fit, clipping and overlap. Not part of the default checks.
/// Run with `bash Tests/run.sh PagePreview`; set BOUGHMATE_PREVIEW_DIR to choose the output folder.
/// docs/images/approval-card.png and approval-card-en.png are copies of its card-script-zh-TW.png and
/// card-script-en.png, which `BOUGHMATE_PREVIEW_ONLY=approval` draws alone. docs/images/menu-bar-room.png is a
/// copy of its menubar-guide.png, drawn by `BOUGHMATE_PREVIEW_ONLY=menubar`.
@main
enum PagePreview {
    @MainActor
    static func main() async throws {
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_DIR"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("boughmate-pages").path)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        // Sample Codex limits come from a stand-in CLI, as in the documentation screenshots.
        let now = Date.now.timeIntervalSince1970
        let codex = scratch.appendingPathComponent("codex")
        try """
        #!/bin/bash
        read -r initialize
        printf '%s\\n' '{"id":1,"result":{}}'
        read -r initialized; read -r account; read -r limits
        printf '%s\\n' '{"id":2,"result":{"account":{"type":"chatgpt","email":"demo@example.com","planType":"plus"}}}'
        printf '%s\\n' '{"id":3,"result":{"rateLimits":{"primary":{"usedPercent":38,"windowDurationMins":300,"resetsAt":\(Int(now) + 7_300)},"secondary":{"usedPercent":74,"windowDurationMins":10080,"resetsAt":\(Int(now) + 266_000)}}}}'
        """.write(to: codex, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: codex.path)
        setenv("CODEX_CLI_PATH", codex.path, 1)
        let claudeFile = scratch.appendingPathComponent("claude-usage.json")
        try ClaudeUsage.save(ClaudeUsage.Snapshot(updatedAt: .now.addingTimeInterval(-180), windows: [
            AIUsageWindow(usedPercent: 12, windowDurationMins: 300, resetsAt: now + 10_900),
            AIUsageWindow(usedPercent: 45, windowDurationMins: 10_080, resetsAt: now + 352_000)
        ]), at: claudeFile)

        NSApplication.shared.setActivationPolicy(.accessory)
        if ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_ONLY"] == "menubar" { return try await menuBar(output) }
        try await statistics(output)
        if ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_ONLY"] == "stats" { return }
        try await approvalCards(output)
        if ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_ONLY"] == "approval" { return }
        try await devServers(output)
        if ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_ONLY"] == "servers" { return }
        try await menuBar(output)
        let (controller, cleanUp) = makeController()
        defer { cleanUp() }
        controller.claudeUsageFile = claudeFile
        controller.reloadClaudeUsage()
        // Eleven weeks of made-up days, busier midweek and quiet at weekends.
        let historyDays = UsageHistory.dayCalendar()
        var history = UsageHistory()
        for back in 0..<76 {
            let date = historyDays.date(byAdding: .day, value: -back, to: .now)!
            let isWeekend = historyDays.isDateInWeekend(date)
            guard back < 9 || back % (isWeekend ? 3 : 11) != 1 else { continue }
            let wave = 1.2 + sin(Double(back) / 5) + (back % 4 == 0 ? 0.9 : 0)
            history.days[UsageHistory.key(date, calendar: historyDays)] = .init(
                claude: Int(wave * (isWeekend ? 400_000 : 1_900_000)), codex: back % 3 == 0 ? Int(wave * 900_000) : 0)
        }
        let historyFile = scratch.appendingPathComponent("usage-history.json")
        try JSONEncoder().encode(history).write(to: historyFile)
        controller.usageHistoryStore = UsageHistoryStore(file: historyFile, claudeLogs: [], codexLogs: [])
        await controller.refreshUsageHistory()
        // Twenty-five earlier samples with some movement, so the trend charts have a shape.
        let samples = (0..<25).map { index in
            let wave = sin(Double(index) / 3)
            return SystemStatus.Snapshot(
                cpu: 0.22 + 0.15 * wave + (index % 7 == 0 ? 0.3 : 0),
                memory: .init(used: UInt64(13_000_000_000 + 400_000_000 * (1 + wave)), total: 17_179_869_184),
                battery: .init(fraction: 0.85, isCharging: false), thermal: .nominal,
                disk: .init(free: 168_460_000_000, total: 494_380_000_000),
                network: .init(download: 40_000 + 30_000 * max(0, wave) + Double(index % 5) * 9_000,
                               upload: 6_000 + 4_000 * max(0, -wave)))
        }
        controller.systemStatus.display(SystemStatus.Snapshot(
            cpu: 0.25, memory: .init(used: 13_636_000_000, total: 17_179_869_184),
            battery: .init(fraction: 0.85, isCharging: false), thermal: .fair,
            disk: .init(free: 168_460_000_000, total: 494_380_000_000),
            network: .init(download: 1_240_000, upload: 31_000),
            fans: [Fan(speed: 2694, minimum: 1200, maximum: 5779), Fan(speed: 2909, minimum: 1200, maximum: 6241)],
            temperature: 88
        ), after: samples)
        controller.lyrics.consume(Data(#"""
        {"type":"nowPlaying","title":"Night Walk","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":false}
        """#.utf8))
        await controller.refreshCodexUsage()
        controller.calendarModel.showSample(sampleAgenda())
        controller.toggle()

        func page(_ tab: NotchTab, _ name: String) async throws {
            controller.selectedTab = tab
            let size = CGSize(width: tab == .agents ? controller.agentsPageWidth : pageWidth(tab), height: NotchView.headerHeight + pageHeight(tab, controller))
            try await write(NotchView(controller: controller), size: size, to: output.appendingPathComponent(name))
            print("wrote \(name)")
        }

        // The agents page first: nobody, then one, four and ten agents, with requests short and long.
        controller.readHookState = { $0 == .codex ? .outdated : .installed }
        controller.refreshHookStates()
        // Every animal faces its foe, which stands on the right.
        let heroes = HStack(spacing: 14) {
            ForEach(QuestAnimal.all, id: \.self) { QuestSprite(controller: controller, animal: $0, pose: .walk, size: 42) }
        }
        try await write(heroes.padding(9).background(.black), size: CGSize(width: 844, height: 60), to: output.appendingPathComponent("animals.png"))
        try await page(.agents, "agents-empty.png")
        controller.approvalHookWaits = { _ in true }
        controller.claudeNoticesEnabled = true
        controller.codexNoticesEnabled = true
        // One finishes and levels up, the next thinks, then sets out; then a full field.
        func send(_ kind: String, _ project: String) {
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: 90, info: ["kind": kind, "source": "claude", "session": project, "project": project],
                request: AgentApproval.Request(tool: "", summary: ""), wait: 60))
        }
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        // A turn without a tool levels up too, but beats no monster.
        for kind in ["UserPromptSubmit", "Stop"] { send(kind, "website") }
        for (project, turns) in [("lingtype", 5), ("mobile-app-android", 2), ("docs", 1)] {
            for _ in 0..<turns {
                send("UserPromptSubmit", project)
                controller.receiveReport(AgentReport(session: "claude:" + project, step: .using(AgentActivity(kind: .edit, object: "a.swift")!, helper: nil)))
                send("Stop", project)
            }
        }
        // The last to finish, while its win shows; then the camp with the week and whoever finished.
        try await page(.agents, "agents-win-last.png")
        try await circles(controller, "circle-level.png", output)
        controller.expireWins(now: .distantFuture)
        try await circles(controller, "circle-camp.png", output)
        try await page(.agents, "agents-log.png")
        for language in [SettingsLanguage.english, .japanese] {
            controller.settingsLanguage = language
            try await page(.agents, "agents-log-\(language.rawValue).png")
        }
        controller.settingsLanguage = .traditionalChinese
        controller.readHookState = { _ in .outdated }
        controller.refreshHookStates()
        for width in [900, 480, 360] as [CGFloat] {
            controller.agentsPageWidth = width
            try await page(.agents, "agents-log-\(Int(width)).png")
        }
        controller.agentsPageWidth = NotchQuestView.width
        // The same with the terminal's own names for the tabs, at rest and at work.
        let titles = ["/dev/ttys001": "✳ 修正登入後的導向", "/dev/ttys002": "✳ Add dark mode to the settings page", "/dev/ttys003": "✳ 整理文件"]
        controller.activation = { _ in { true } }
        controller.readTerminalPermissions = { _ in [:] }
        controller.readTabTitle = { titles[$0.tty] }
        controller.setKnowsTerminalTabs(true)
        for kind in ["UserPromptSubmit", "Stop", "UserPromptSubmit"] {
            for (tty, project) in [("/dev/ttys001", "website"), ("/dev/ttys002", "mobile-app-android"), ("/dev/ttys003", "docs")] {
                controller.handleAgentEvent(["kind": kind, "source": "claude", "session": "tab" + tty.suffix(1), "project": project,
                                             "app": TerminalTab.App.ghostty.rawValue, "tty": tty])
            }
            try await Task.sleep(for: .milliseconds(100))
            guard kind != "UserPromptSubmit" || controller.wins.isEmpty else { continue }
            controller.expireWins(now: .distantFuture)
            try await page(.agents, kind == "Stop" ? "agents-topics-rest.png" : "agents-topics.png")
        }
        for session in 1...3 { controller.handleAgentEvent(["kind": "SessionEnd", "source": "claude", "session": "tab\(session)"]) }
        controller.setKnowsTerminalTabs(false)
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        send("UserPromptSubmit", "lingtype")
        controller.noteContext(["session": "lingtype", "left": "21"])
        try await page(.agents, "agents-thinking.png")
        for (index, (project, tool)) in [("lingtype", "Edit"), ("api", "Bash"), ("docs", "Read"), ("infra", "Bash"), ("blog", "Edit"),
                                         ("mobile-app-android", "Grep")].enumerated() {
            if index > 0 { send("UserPromptSubmit", project) }
            controller.receiveReport(AgentReport(session: "claude:" + project, step: .using(
                AgentActivity(tool: tool, input: ["file_path": "/a/b.swift", "command": "make", "pattern": "x"])!, helper: nil)))
            if index == 0 {
                try await page(.agents, "agents-lone.png")
                controller.expireWins(now: .distantFuture)
                try await circles(controller, "circle-one.png", output)
            }
        }
        try await page(.agents, "agents-field.png")
        controller.showsQuestLog = true
        try await page(.agents, "agents-field-log.png")
        controller.showsQuestLog = false
        try await circles(controller, "circle-six.png", output)
        // Two finish while the others work and one asks, which comes first.
        send("Stop", "lingtype")
        try await circles(controller, "circle-won.png", output)
        send("Stop", "blog")
        send("PermissionRequest", "api")
        try await page(.agents, "agents-win.png")
        controller.settingsLanguage = .english
        try await page(.agents, "agents-win-en.png")
        controller.settingsLanguage = .traditionalChinese
        controller.readHookState = { $0 == .codex ? .outdated : .installed }
        controller.refreshHookStates()
        fillAgents(controller, count: 2)
        try await circles(controller, "circle-asking.png", output)
        try await page(.agents, "agents-old-hooks.png")
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        for count in [1, 4, 10] {
            fillAgents(controller, count: count)
            try await page(.agents, "agents-\(count).png")
        }
        controller.showsAllAgents = true
        controller.showsQuestLog = true
        try await page(.agents, "agents-10-all.png")
        controller.showsQuestLog = false
        controller.showsAllAgents = false
        controller.settingsLanguage = .english
        try await page(.agents, "agents-10-en.png")
        let command = "rm -rf build && xcodebuild -scheme Boughmate -configuration Release archive | tee build.log"
        fillAgents(controller, count: 2, command: command)
        try await page(.agents, "agents-long-request-en.png")
        controller.settingsLanguage = .traditionalChinese
        controller.expireAgentSessions(now: .distantFuture)
        if ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_ONLY"] == "agents" { return }

        controller.homeLayout = HomeLayout(cards: [
            .init(kind: .music, column: 0, row: 0, width: 4, height: 3),
            .init(kind: .cpu, column: 4, row: 0, width: 2, height: 1),
            .init(kind: .memory, column: 4, row: 1, width: 2, height: 1),
            .init(kind: .codex, column: 4, row: 2, width: 2, height: 1)
        ])
        try await page(.home, "home.png")
        // A bright cover, the hardest one to read text on.
        let cover = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            NSGradient(colors: [.systemYellow, .white, .systemPink])!.draw(in: rect, angle: 40)
            return true
        }
        let coverPNG = NSBitmapImageRep(data: cover.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        controller.lyrics.consume(try JSONSerialization.data(withJSONObject: [
            "type": "nowPlaying", "title": "Night Walk", "artist": "Boughmate Sessions", "duration": 211, "elapsed": 74,
            "playing": false, "artworkKey": "cover", "artwork": coverPNG.base64EncodedString()]))
        try await page(.home, "home-cover.png")
        controller.homeLayout = HomeLayout(cards: [
            .init(kind: .timer, column: 0, row: 0, width: 3, height: 2),
            .init(kind: .calendar, column: 3, row: 0, width: 3, height: 2),
            .init(kind: .network, column: 0, row: 2, width: 3, height: 1),
            .init(kind: .disk, column: 3, row: 2, width: 3, height: 1)
        ])
        try await page(.home, "home-timer-calendar.png")
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            controller.selectedTab = .home
            controller.isEditingHome = true
            try await page(.home, "home-editing-\(language.rawValue).png")
            controller.isEditingHome = false
        }
        controller.settingsLanguage = .traditionalChinese
        try await page(.status, "status.png")
        try await page(.aiUsage, "ai-usage.png")
        try await page(.timer, "timer-idle.png")
        controller.countdown.start(at: .now - 95)
        try await page(.timer, "timer-running.png")
        controller.countdown.pause()
        try await page(.timer, "timer-paused.png")
        try await page(.calendar, "calendar.png")
        controller.calendarModel.showSample(quietWeekAgenda())
        try await page(.calendar, "calendar-quiet-week.png")
        controller.calendarModel.showSample(sampleAgenda())
        try await page(.appManager, "app-manager.png")
        // Every app pinned fills the selector to its twelve tabs, over the narrowest grid page.
        let pinnedBefore = controller.pinnedApps
        for app in NotchTab.apps where !controller.pinnedApps.contains(app) { controller.togglePinnedApp(app) }
        try await page(.appManager, "app-manager-all-pinned.png")
        try await page(.mirror, "mirror-all-pinned.png")
        try await page(.home, "home-all-pinned.png")
        for app in NotchTab.apps where !pinnedBefore.contains(app) { controller.togglePinnedApp(app) }
        try await page(.keepAwake, "keep-awake.png")
        controller.keepAwake.turnOn(for: 3600)
        try await page(.keepAwake, "keep-awake-on.png")
        controller.keepAwake.turnOff()
        try await page(.shelf, "shelf-empty.png")
        let shelfFiles = try sampleShelfFiles(in: scratch)
        controller.shelf.add(shelfFiles)
        try await page(.shelf, "shelf.png")
        controller.shelf.removeAll()
        controller.shelf.add(Array(shelfFiles.prefix(1)))
        try await page(.shelf, "shelf-one.png")
        controller.shelf.removeAll()
        // The preview carries no camera usage description, so the page shows its no-camera line.
        try await page(.mirror, "mirror-no-camera.png")

        controller.settingsLanguage = .english
        try await page(.status, "status-en.png")
        try await page(.timer, "timer-paused-en.png")
        controller.countdown.reset()
        try await page(.timer, "timer-idle-en.png")
        try await page(.keepAwake, "keep-awake-en.png")
        try await page(.appManager, "app-manager-en.png")
        try await page(.shelf, "shelf-empty-en.png")
        controller.shelf.add(shelfFiles)
        try await page(.shelf, "shelf-en.png")
        controller.shelf.removeAll()
        try await page(.mirror, "mirror-no-camera-en.png")
        controller.settingsLanguage = .japanese
        try await page(.appManager, "app-manager-ja.png")
        try await page(.shelf, "shelf-empty-ja.png")
        try await page(.mirror, "mirror-no-camera-ja.png")
        controller.settingsLanguage = .traditionalChinese

        controller.claudeUsageFile = scratch.appendingPathComponent("missing.json")
        controller.reloadClaudeUsage()
        try await page(.aiUsage, "ai-usage-claude-empty.png")
        controller.calendarModel.showSample(CalendarAgenda(), access: .notDetermined)
        try await page(.calendar, "calendar-not-connected.png")
        controller.toggle()

        controller.calendarModel.showSample(sampleAgenda())
        for (page, name) in [(SettingsCategory.overview, "overview"), (.usageReport, "usage"), (.agentReport, "agents")] {
            controller.settingsCategory = page
            try await write(NotchSettingsView(controller: controller), size: CGSize(width: 860, height: 760),
                            to: output.appendingPathComponent("report-\(name).png"))
            print("wrote report-\(name).png")
        }
        controller.settingsCategory = .calendar
        try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 500),
                        to: output.appendingPathComponent("settings-calendar.png"))
        print("wrote settings-calendar.png")
        controller.settingsCategory = .aiUsage
        try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 960),
                        to: output.appendingPathComponent("settings-ai.png"))
        print("wrote settings-ai.png")
        controller.settingsCategory = .notifications
        try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 900),
                        to: output.appendingPathComponent("settings-notifications.png"))
        print("wrote settings-notifications.png")
        try await pets(controller, output)

        try await collapsedBar(output: output, scratch: scratch)
        exit(0)
    }

    /// A picture, a document with a long name, a folder and others, more than fit across the page.
    private static func sampleShelfFiles(in scratch: URL) throws -> [URL] {
        let folder = scratch.appendingPathComponent("shelf", isDirectory: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("素材", isDirectory: true),
                                                withIntermediateDirectories: true)
        let picture = folder.appendingPathComponent("設計稿-final-v3-最終版.png")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "Resources/AppIcon-transparent.png"), to: picture)
        let names = ["季度報告.pdf", "notes.txt", "Boughmate-0.4.0-macOS-arm64.zip", "會議記錄 2026-12-18.md",
                     "budget.xlsx", "demo.mov"]
        for name in names { try Data(name.utf8).write(to: folder.appendingPathComponent(name)) }
        return [picture] + names.prefix(2).map { folder.appendingPathComponent($0) }
            + [folder.appendingPathComponent("素材")] + names.dropFirst(2).map { folder.appendingPathComponent($0) }
    }

    /// The collapsed bar needs the real panel, which reads the notch from the screen it is on, so
    /// only the screens attached to this Mac can be shown.
    @MainActor
    private static func collapsedBar(output: URL, scratch: URL) async throws {
        let (controller, cleanUp) = makeController()
        defer { cleanUp() }
        controller.compactContent = .status
        controller.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        guard let panel = NSApp.windows.first(where: { $0 is NotchPanel }), let content = panel.contentView else {
            print("FAIL panel missing"); exit(1)
        }
        let display = (panel.screen?.safeAreaInsets.top ?? 0) > 0 ? "notch" : "external"
        // A meeting three and a half minutes away, so the badge reads 4.
        let start = Date.now + 210
        controller.calendarModel.showSample(CalendarAgenda(events: [
            CalendarEvent(id: "sync", title: "設計同步", start: start, end: start + 1800,
                          color: .orange, meeting: MeetingLink.find(in: ["https://meet.google.com/abc-defg-hij"]))
        ]))
        func shoot(_ name: String) async throws {
            try await Task.sleep(for: .seconds(1.5))
            let size = panel.frame.size
            guard let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else {
                throw CocoaError(.fileWriteUnknown)
            }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: output.appendingPathComponent(name))
            print("wrote \(name) (\(Int(size.width))×\(Int(size.height)))")
        }
        guard controller.showsCompactMeeting, controller.meetingBanner?.id == "sync" else {
            print("FAIL meeting badge or banner missing"); exit(1)
        }
        try await shoot("collapsed-meeting-banner-\(display).png")
        controller.dismissMeetingBanner()
        try await shoot("collapsed-meeting-\(display).png")
        controller.countdown.setDuration(10 * 60)
        controller.countdown.start()
        controller.lyrics.consume(Data(#"""
        {"type":"nowPlaying","title":"Night Walk","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":true}
        """#.utf8))
        guard controller.showsCompactTimer && controller.showsCompactDisc else {
            print("FAIL timer or record missing"); exit(1)
        }
        try await shoot("collapsed-meeting-timer-record-\(display).png")
        controller.countdown.reset()
        controller.shelf.add(try sampleShelfFiles(in: scratch.appendingPathComponent("collapsed")))
        guard controller.showsCompactShelf else { print("FAIL tray missing"); exit(1) }
        try await shoot("collapsed-shelf-\(display).png")
        // Two servers that agents forgot, left of everything else.
        controller.keepAwake.turnOn(for: 3600)
        defer { controller.keepAwake.turnOff() }
        controller.devServers.scan = { [server(1, "landing-page", "vite", [4199], 51, .agent(.claude, .ended)),
                                        server(2, "design-kit", "storybook", [6006], 3, .agent(.claude, .idle(since: .now - 3900)))] }
        controller.devServers.show(to: .page)
        for _ in 0..<100 where !controller.showsCompactDevServers { try await Task.sleep(for: .milliseconds(20)) }
        guard controller.showsCompactDevServers else { print("FAIL dev servers circle missing"); exit(1) }
        try await shoot("collapsed-servers-\(display).png")
        controller.compactContent = .none
        controller.thickness = 12
        try await shoot("collapsed-shelf-thin-\(display).png")
        controller.thickness = 72
        try await shoot("collapsed-shelf-thick-\(display).png")
        print("collapsed bar rendered on the \(display) display only; no other screen is attached")
    }

    /// The approval card for a command, a question, several, and a plan, in every language; then the
    /// smallest and largest notice size, and a card narrower than it wants to be.
    @MainActor
    private static func approvalCards(_ output: URL) async throws {
        let (controller, cleanUp) = makeController()
        defer { cleanUp() }
        controller.claudeNoticesEnabled = true
        controller.codexNoticesEnabled = true
        controller.approvalHookWaits = { _ in true }
        var connection = 500
        func ask(_ tool: String, _ input: [String: Any]) {
            connection += 1
            let event: [String: Any] = ["hook_event_name": "PermissionRequest", "session_id": "ask", "tool_name": tool, "tool_input": input]
            let request = AgentApproval.request(from: try! JSONSerialization.data(withJSONObject: event))!
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: connection, info: ["kind": "PermissionRequest", "source": "claude", "session": "ask", "id": "ask:\(connection)",
                                               "project": "boughmate"], request: request, wait: 60))
        }
        func shoot(_ name: String, maxWidth: CGFloat = 2000) async throws {
            guard let notice = controller.notices.visible, let pending = controller.visiblePendingApproval else {
                print("FAIL no card for \(name)"); exit(1)
            }
            let size = CGSize(width: min(controller.approvalCardWidth, maxWidth) + 24, height: controller.approvalCardHeight + 24)
            try await write(ApprovalCard(controller: controller, notice: notice, pending: pending, maxWidth: maxWidth).padding(12)
                .background(Color(white: 0.35)), size: size, to: output.appendingPathComponent(name + ".png"))
            print("wrote \(name).png (\(Int(size.width))×\(Int(size.height)))")
        }
        func choose(_ option: Int) {
            guard let notice = controller.notices.visible, let pending = controller.visiblePendingApproval else { return }
            controller.approvalCardShown = (pending.face, .distantPast)
            controller.chooseFromCard(notice, pending, option: option)
        }
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            let text = CardSample(language), code = language.rawValue
            ask("Bash", ["command": "swift build -c release", "description": text.reason])
            try await shoot("card-command-\(code)")
            ask("Bash", ["command": "cd app\nswift build -c release > build.log 2>&1 & b=$!\nbash Tests/run.sh; echo \"checks $?\"; wait $b\nrm -f out/*.png\nfor page in home status; do ./shoot.sh $page; done\ncurl -s https://example.com/report -d @build.log",
                         "description": text.reason])
            try await shoot("card-script-\(code)")
            ask("AskUserQuestion", ["questions": [text.single]])
            try await shoot("card-single-\(code)")
            ask("AskUserQuestion", ["questions": [text.multiple]])
            choose(0)
            choose(2)
            try await shoot("card-multi-\(code)")
            ask("AskUserQuestion", ["questions": [text.single, text.multiple]])
            try await shoot("card-several-first-\(code)")
            choose(1)
            try await shoot("card-several-last-\(code)")
            ask("ExitPlanMode", ["plan": text.plan])
            try await shoot("card-plan-\(code)")
            ask("ExitPlanMode", ["plan": Array(repeating: text.plan, count: 6).joined(separator: "\n")])
            try await shoot("card-plan-long-\(code)")
        }
        controller.settingsLanguage = .english
        let text = CardSample(.english)
        for size in [NotchController.noticeSizeRange.lowerBound, NotchController.noticeSizeRange.upperBound] {
            controller.noticeSize = size
            ask("AskUserQuestion", ["questions": [text.single, text.multiple]])
            choose(1)
            try await shoot("card-several-size\(Int(size))")
            ask("ExitPlanMode", ["plan": text.plan])
            try await shoot("card-plan-size\(Int(size))")
        }
        controller.noticeSize = NotchController.defaultNoticeSize
        ask("AskUserQuestion", ["questions": [text.single, text.multiple]])
        choose(1)
        try await shoot("card-several-narrow", maxWidth: 230)
        ask("ExitPlanMode", ["plan": text.plan])
        try await shoot("card-plan-narrow", maxWidth: 230)
        // The hint to scroll shares its row with the most buttons on the second of several questions.
        let long = String(repeating: "This option goes on about what it would mean. ", count: 5)
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            ask("AskUserQuestion", ["questions": [CardSample(language).single, [
                "question": String(repeating: "A long question that explains itself first. ", count: 5), "header": "Long",
                "multiSelect": false, "options": (1...4).map { ["label": "Option \($0)", "description": long] }], CardSample(language).multiple]])
            choose(0)
            // Codex asks behind the question under way.
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: 900, info: ["kind": "PermissionRequest", "source": "codex", "session": "behind", "id": "behind:1"],
                request: AgentApproval.Request(tool: "Bash", summary: "ls"), wait: 60))
            try await shoot("card-question-long-\(language.rawValue)")
            controller.handleAgentEvent(["kind": "Interrupt", "source": "codex", "session": "behind"])
        }
    }

    /// What Claude would ask, in the language it would ask it in.
    private struct CardSample {
        let reason: String, single: [String: Any], multiple: [String: Any], plan: String

        init(_ language: SettingsLanguage) {
            func question(_ text: String, _ topic: String, _ options: [(String, String)], many: Bool = false) -> [String: Any] {
                ["question": text, "header": topic, "multiSelect": many, "options": options.map { ["label": $0.0, "description": $0.1] }]
            }
            switch language {
            case .traditionalChinese:
                reason = "建置正式版"
                single = question("快取要存在哪裡？", "快取", [
                    ("記憶體（建議）", "最快，App 關掉就清空"), ("磁碟", "重開後還在，要處理過期和清理"), ("不快取", "每次都重新讀取")])
                multiple = question("這次要一起處理哪些項目？", "範圍", [
                    ("測試", "補上快取命中與過期的測試"), ("文件", "更新模組說明"), ("設定頁", "加上清除快取的按鈕"), ("遷移", "搬走舊的暫存檔")], many: true)
                plan = "# 加上讀值快取\n\n## 做法\n\n1. 新增 `ReadingCache`，以 **actor** 保護狀態\n2. `StatusModel` 先查快取，過期才重新讀取\n3. 設定頁加上「清除快取」\n\n```swift\nactor ReadingCache {\n    var entries: [String: Entry] = [:]\n}\n```\n\n## 驗證\n\n- 跑 `bash Tests/run.sh --headless`\n- 手動切換網路，確認不會顯示舊讀值"
            case .english:
                reason = "Build the release version"
                single = question("Where should the cache live?", "Cache", [
                    ("Memory (Recommended)", "Fastest, and gone when the app quits"), ("Disk", "Survives a restart, but needs expiry and cleanup"),
                    ("No cache", "Read it again every time")])
                multiple = question("Which of these should be part of this change?", "Scope", [
                    ("Tests", "Cover cache hits and expiry"), ("Docs", "Update the module page"), ("Settings", "Add a button that clears the cache"),
                    ("Migration", "Move the old temporary files")], many: true)
                plan = "# Cache the readings\n\n## Approach\n\n1. Add `ReadingCache`, an **actor** that guards its state\n2. `StatusModel` asks the cache first and reads again only once an entry expires\n3. Add Clear Cache to the settings page\n\n```swift\nactor ReadingCache {\n    var entries: [String: Entry] = [:]\n}\n```\n\n## Verification\n\n- Run `bash Tests/run.sh --headless`\n- Switch networks by hand and check that no stale reading shows"
            case .japanese:
                reason = "リリース版をビルド"
                single = question("キャッシュはどこに置きますか？", "キャッシュ", [
                    ("メモリ（推奨）", "最速。アプリを終了すると消えます"), ("ディスク", "再起動後も残りますが、期限切れと掃除の処理が必要です"),
                    ("キャッシュしない", "毎回読み直します")])
                multiple = question("今回の変更に含めるものを選んでください。", "範囲", [
                    ("テスト", "キャッシュの命中と期限切れを確認"), ("ドキュメント", "モジュールの説明を更新"), ("設定画面", "キャッシュを消すボタンを追加"),
                    ("移行", "古い一時ファイルを移動")], many: true)
                plan = "# 読み取り値をキャッシュする\n\n## 方針\n\n1. 状態を **actor** で守る `ReadingCache` を追加\n2. `StatusModel` はまずキャッシュを見て、期限切れのときだけ読み直す\n3. 設定画面に「キャッシュを消去」を追加\n\n```swift\nactor ReadingCache {\n    var entries: [String: Entry] = [:]\n}\n```\n\n## 確認\n\n- `bash Tests/run.sh --headless` を実行\n- ネットワークを切り替え、古い値が出ないことを確認"
            }
        }
    }

    /// The quest page while nobody works, at each width in all languages side by side: a usual week, one
    /// with little in it, last week, very long times, and a log from before turns were timed.
    @MainActor
    private static func statistics(_ output: URL) async throws {
        let calendar = Calendar.current, week = calendar.dateInterval(of: .weekOfYear, for: .now)!.start
        let today = calendar.dateComponents([.day], from: week, to: .now).day!
        typealias Turn = (project: String, animal: String, day: Int, count: Int, time: TurnTime)
        func minutes(_ working: Double, _ waiting: Double = 0, untimed: Double = 0) -> TurnTime {
            TurnTime(working: working * 60, waiting: waiting * 60, untimed: untimed * 60)
        }
        let usual: [Turn] = [("boughmate", "campFox", 0, 4, minutes(24, 3)), ("docs", "nightOwl", 0, 1, minutes(12)),
                             ("boughmate", "campFox", 1, 3, minutes(41, 5)), ("lingtype", "napBear", 3, 5, minutes(19)),
                             ("boughmate", "campFox", 3, 2, minutes(65, 2)), ("lingtype", "napBear", 4, 2, minutes(33, untimed: 40)),
                             ("docs", "nightOwl", 6, 1, minutes(33, 1))]
        let little: [Turn] = [("api", "pondFrog", today, 1, minutes(0.4, untimed: 9))]
        let long: [Turn] = [("mobile-app-android", "campFox", 0, 90, minutes(2_239, 111, untimed: 9)), ("ci", "nightOwl", 0, 40, minutes(60)),
                            ("boughmate", "napBear", max(0, today - 1), 20, minutes(2.9)), ("docs", "pondFrog", today, 2, minutes(700, 3))]
        let states: [(name: String, turns: [Turn], isLast: Bool, isTimed: Bool)] = [
            ("usual", usual, false, true), ("little", little, false, true), ("last-week", usual, true, true),
            ("long", long, false, true), ("untimed", usual, false, false)
        ]
        for (name, turns, isLast, isTimed) in states {
            var log = QuestLog(), wins: [String: Int] = [:]
            for turn in turns where isLast || turn.day <= today {
                let day = calendar.date(byAdding: .day, value: turn.day - (isLast ? 7 : 0), to: week)!
                for _ in 0..<turn.count {
                    let before = wins[turn.project, default: 0]
                    wins[turn.project] = before + 1
                    log.record(turn.project, animal: turn.animal, from: QuestLevel.level(wins: before), level: QuestLevel.level(wins: before + 1),
                               time: turn.time, at: calendar.date(byAdding: .hour, value: 12, to: day)!)
                }
            }
            var saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as! [String: Any]
            if !isTimed {
                var latest = saved["latest"] as! [String: Any]
                latest["days"] = nil
                latest["projects"] = (latest["projects"] as! [String: [String: Any]]).mapValues { $0.filter { $0.key != "time" } }
                saved["latest"] = latest
            }
            let pages = SettingsLanguage.allCases.map { language in
                let (controller, cleanUp) = makeController(saved: [
                    "quest.log": try! JSONSerialization.data(withJSONObject: saved),
                    "quest.wins": Dictionary(uniqueKeysWithValues: wins.map { (QuestLevel.key($0.key), $0.value) })
                ])
                controller.settingsLanguage = language
                controller.readHookState = { $0 == .claude ? .installed : .notInstalled }
                controller.refreshHookStates()
                for kind in ["UserPromptSubmit", "Interrupt"] { controller.handleAgentEvent(["kind": kind, "source": "claude", "session": "s"]) }
                return (controller: controller, cleanUp: cleanUp)
            }
            defer { pages.forEach { $0.cleanUp() } }
            for width in name == "untimed" ? [600] : [360, 480, 600, 900] as [CGFloat] {
                pages.forEach { $0.controller.agentsPageWidth = width }
                let height = NotchQuestView.contentHeight(pages[0].controller)
                let sheet = VStack(spacing: 12) {
                    ForEach(pages.indices, id: \.self) { index in
                        NotchQuestView(controller: pages[index].controller).frame(width: width, height: height).background(.black).clipped()
                    }
                }
                try await write(sheet, size: CGSize(width: width, height: 3 * height + 24), to: output.appendingPathComponent("stats-\(name)-\(Int(width)).png"))
                print("wrote stats-\(name)-\(Int(width)).png")
            }
        }
    }

    @MainActor
    private static func makeController(saved: [String: Any] = [:]) -> (NotchController, () -> Void) {
        let suite = "Boughmate.pages." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        for (key, value) in saved { defaults.set(value, forKey: key) }
        defaults.set(true, forKey: "onboarding.completed")
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        // Fans whatever Mac draws this, set by a stand-in so no password is asked for.
        let controller = NotchController(defaults: defaults, fanControl: FanControl(hasFans: true, launch: { _, _ in .failed }))
        controller.devServers.scan = { [] }
        controller.menuBarIcons.read = { [] }
        controller.motion = .off
        controller.petEnabled = false
        controller.autoHide = false
        return (controller, { defaults.removePersistentDomain(forName: suite) })
    }

    /// A meeting in four minutes with a Zoom link, then three more today and tomorrow, and an
    /// all-day event the day after.
    private static func sampleAgenda() -> CalendarAgenda {
        let now = Date.now
        let dayAfter = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now))!
        func event(_ id: String, _ title: String, in minutes: Double, length: Double, color: Color,
                   link: String? = nil) -> CalendarEvent {
            CalendarEvent(id: id, title: title, start: now + minutes * 60, end: now + (minutes + length) * 60,
                          color: color, meeting: MeetingLink.find(in: [link]))
        }
        return CalendarAgenda(events: [
            event("standup", "產品週會", in: 4, length: 30, color: .orange, link: "https://us02web.zoom.us/j/123"),
            event("review", "設計審查：首頁卡片與計時器", in: 75, length: 45, color: .blue),
            event("lunch", "與 Mina 午餐", in: 180, length: 60, color: .green),
            event("tomorrow", "一對一", in: 24 * 60, length: 30, color: .purple),
            CalendarEvent(id: "trip", title: "台中出差", start: dayAfter, end: dayAfter + 86399, color: .teal, isAllDay: true)
        ])
    }

    /// Nothing left today, the next meeting four days out, and all-day events in between.
    private static func quietWeekAgenda() -> CalendarAgenda {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        func allDay(_ id: String, _ title: String, _ offset: Int, _ color: Color) -> CalendarEvent {
            CalendarEvent(id: id, title: title, start: day(offset), end: day(offset + 1) - 1, color: color, isAllDay: true)
        }
        let review = day(4) + 10.5 * 3600
        let opening = day(11) + 18 * 3600
        return CalendarAgenda(events: [
            allDay("escape", "和小紅密室逃脫", 1, .teal),
            CalendarEvent(id: "review", title: "績效考核報告 (8E01)", start: review, end: review + 1800, color: .red),
            allDay("card", "信用卡結帳（台新）", 5, .blue),
            allDay("sing", "和學唱歌", 7, .teal),
            CalendarEvent(id: "opening", title: "Graniph 搶先開幕！", start: opening, end: opening + 3600, color: .gray)
        ])
    }

    private static func server(_ number: pid_t, _ project: String, _ tool: String, _ ports: [UInt16], _ hours: Double,
                               _ owner: DevServer.Owner) -> DevServer {
        // No process has a pid this high, so stopping a sample reaches nothing.
        DevServer(id: .init(pid: 10_000_000 + number, started: .now - hours * 3600), project: project,
                  folder: "/Users/me/Documents/" + project, tool: tool, ports: ports, owner: owner, session: nil)
    }

    /// The dev servers page: every state of an agent, several ports and what stopping looks like, in every
    /// language and from narrow to wide, then more rows than fit, and none.
    @MainActor
    private static func devServers(_ output: URL) async throws {
        let (controller, cleanUp) = makeController()
        defer { cleanUp() }
        let model = controller.devServers
        func since(_ minutes: Double) -> DevServer.Owner { .agent(.claude, .idle(since: .now - minutes * 60)) }
        let forgotten = server(1, "landing-page", "vite", [4199], 51.3, .agent(.claude, .ended))
        let idle = server(9, "design-kit", "storybook", [6006], 3.2, since(65))
        let busy = server(2, "customer-dashboard-frontend", "vite", [5173, 24678], 0.4, .agent(.claude, .working))
        let mine = server(4, "website", "rails", [3000], 3.2, .person)
        let longName = server(10, "customer-dashboard-storybook", "storybook", [6007], 23.9, since(700))
        let codex = server(3, "invoice-api", "http.server", [8000], 1.1, .agent(.codex, .unknown))
        let several = [forgotten, busy, codex, mine, server(7, "docs", "astro", [4000], 5, .person), server(8, "blog", "hugo", [1313], 9, .person)]
        func draw(_ servers: [DevServer], _ name: String, width: CGFloat = NotchDevServersView.width) async throws {
            model.scan = { servers }
            model.show(to: nil)
            model.show(to: .page)
            for _ in 0..<100 where model.servers != servers { try await Task.sleep(for: .milliseconds(20)) }
            try await snapshot(name, servers, width)
        }
        func snapshot(_ name: String, _ servers: [DevServer], _ width: CGFloat = NotchDevServersView.width) async throws {
            let size = CGSize(width: width, height: NotchView.headerHeight + NotchDevServersView.contentHeight(servers, width: width))
            try await write(NotchView(controller: controller), size: size, to: output.appendingPathComponent("servers-\(name).png"))
            print("wrote servers-\(name).png")
        }
        controller.toggle()
        controller.selectedTab = .devServers
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            for (name, width) in [("", NotchDevServersView.width), ("-360", 360)] as [(String, CGFloat)] {
                try await draw([forgotten, idle, busy], language.rawValue + name, width: width)
                model.askToStop(busy.id)
                try await snapshot(language.rawValue + "-confirming" + name, [forgotten, idle, busy], width)
                model.keepRunning(busy.id)
                try await draw([longName, codex, mine], language.rawValue + "-other" + name, width: width)
            }
            try await draw([], language.rawValue + "-empty")
        }
        controller.settingsLanguage = .traditionalChinese
        try await draw(several, "scrolls")
        try await draw([mine], "one")
        let many = server(5, "monorepo", "node", [3000, 3001, 3002, 3003, 4000, 5173, 24678], 30, .agent(.claude, .working))
        let hidden = server(6, "rails-shop", "puma", [3000], 0, .unknown)
        try await draw([many, hidden], "ports")
        try await draw([many, hidden], "ports-360", width: 360)
        try await draw([many, hidden], "ports-900", width: 900)
        DevServers.patience = .seconds(3)
        model.askToStop(many.id)
        model.stop(many.id)
        try await snapshot("stopping", [many, hidden])
        for _ in 0..<300 where model.stopPhases[many.id] != .refused { try await Task.sleep(for: .milliseconds(20)) }
        try await snapshot("refused", [many, hidden])
        controller.backgroundTheme = .snow
        try await draw([forgotten, idle, busy], "snow")
        controller.backgroundTheme = .classic
        // An agent that only just stopped is not forgotten yet, so its mark is not yellow.
        try await draw([forgotten, server(11, "design-kit", "storybook", [6006], 3.2, since(12)), busy], "just-idle")

        // The circle from the thinnest bar to the thickest, with few and many.
        let circles = VStack(spacing: 8) {
            ForEach([1, 4, 12, 28], id: \.self) { count in
                let counted = DevServers()
                HStack(spacing: 10) {
                    ForEach([12, 16, 20, 24, 28, 32, 40, 60] as [CGFloat], id: \.self) {
                        CompactDevServersButton(devServers: counted, language: .traditionalChinese, diameter: $0) {}
                    }
                }
                .onAppear {
                    counted.scan = { (0..<count).map { server(pid_t($0), "site-\($0)", "vite", [3000], 30, .agent(.claude, .ended)) } }
                    counted.show(to: .circle)
                }
            }
        }
        try await write(circles, size: CGSize(width: 340, height: 300), to: output.appendingPathComponent("servers-circles.png"))
        controller.settingsCategory = .notch
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 1500),
                            to: output.appendingPathComponent("servers-settings-\(language.rawValue).png"))
            print("wrote servers-settings-\(language.rawValue).png")
        }
        model.show(to: nil)
    }

    /// The collapsed bar beside made-up menu bar icons: with room, with its pet on the left, and narrowed. The
    /// panel is never shown and the real menu bar is neither read nor changed.
    @MainActor
    private static func menuBar(_ output: URL) async throws {
        guard let screen = NSScreen.screens.first else { return print("SKIP the menu bar: this Mac has no display") }
        let bounds = FullScreenDetector.bounds(of: screen), shown = CGRect(x: bounds.midX - 260, y: 0, width: 520, height: 44)
        let symbols = ["wifi", "battery.75percent", "magnifyingglass", "switch.2", "speaker.wave.2.fill", "cloud", "display", "bell"]
        func strip(_ controller: NotchController, _ panel: NSPanel, firstIcon: CGFloat) -> some View {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.55, green: 0.66, blue: 0.78), Color(red: 0.75, green: 0.7, blue: 0.72)],
                               startPoint: .leading, endPoint: .trailing)
                HStack(spacing: 0) {
                    ForEach(symbols, id: \.self) { Image(systemName: $0).font(.system(size: 14)).frame(width: 38, height: 33) }
                }
                .foregroundStyle(.white)
                .offset(x: firstIcon - shown.minX)
                NotchView(controller: controller)
                    .frame(width: panel.frame.width, height: panel.frame.height)
                    .offset(x: panel.frame.minX - shown.minX)
                UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10).fill(.black)
                    .frame(width: controller.cameraWidth, height: controller.cameraInset)
                    .offset(x: (shown.width - controller.cameraWidth) / 2)
            }
            .frame(width: shown.width, height: shown.height)
            .clipped()
        }
        let all: [CGFloat] = [230, 180, 150, 110]
        for (name, content, rooms) in [("guide", .status, Array(all.prefix(3))), ("status", .status, all), ("agents", .agents, all),
                                       ("music", .music, all), ("none", .none, all)] as [(String, CompactContent, [CGFloat])] {
            var rows: [(NotchController, NotchPanel, CGFloat, () -> Void)] = []
            // Points from the middle of the bar to the first icon.
            for room in rooms {
                let (controller, cleanUp) = makeController()
                let first = bounds.midX + room
                controller.menuBarIcons.read = { [CGRect(x: first, y: bounds.minY, width: 38, height: 33)] }
                controller.petEnabled = true
                controller.compactDevServers = .off
                controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Night Walk by the River","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":true}"#.utf8))
                controller.systemStatus.display(SystemStatus.Snapshot(
                    cpu: 0.25, memory: .init(used: 13_636_000_000, total: 17_179_869_184), battery: .init(fraction: 0.85, isCharging: false),
                    thermal: .nominal, disk: .init(free: 168_460_000_000, total: 494_380_000_000), network: .init(download: 1_240_000, upload: 31_000)))
                let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
                controller.panel = panel
                controller.compactContent = content
                controller.trackChanged()
                rows.append((controller, panel, first, cleanUp))
            }
            defer { rows.forEach { $0.3() } }
            let sheet = VStack(spacing: 8) {
                ForEach(rows.indices, id: \.self) { strip(rows[$0].0, rows[$0].1, firstIcon: rows[$0].2) }
            }
            try await write(sheet, size: CGSize(width: shown.width, height: CGFloat(rows.count) * (shown.height + 8) - 8),
                            to: output.appendingPathComponent("menubar-\(name).png"))
            print("wrote menubar-\(name).png, widths \(rows.map { Int($0.0.collapsedWidth) })")
        }
        let (controller, cleanUp) = makeController()
        defer { cleanUp() }
        controller.settingsCategory = .notch
        controller.compactContent = .status
        controller.menuBarIcons.read = { [CGRect(x: bounds.midX + 140, y: bounds.minY, width: 38, height: 33)] }
        controller.panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        controller.compactDiscEnabled = false
        // Only the app gives the tuck a menu bar, so this finds no line left of the arrow and shows the hint.
        controller.menuBarTuck.setOn(true)
        controller.menuBarTuck.click()
        for language in SettingsLanguage.allCases {
            controller.settingsLanguage = language
            try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 1500),
                            to: output.appendingPathComponent("menubar-settings-\(language.rawValue).png"))
            print("wrote menubar-settings-\(language.rawValue).png")
        }
    }

    /// The collapsed circle from the thinnest bar to the thickest.
    @MainActor
    private static func circles(_ controller: NotchController, _ name: String, _ output: URL) async throws {
        let row = HStack(spacing: 10) {
            ForEach([20, 24, 30, 40, 60] as [CGFloat], id: \.self) { CompactAgentButton(controller: controller, diameter: $0) {} }
        }
        // The fight in the bar: by default, narrow, thin and large.
        let bars = VStack(spacing: 8) {
            ForEach([[244, 32], [140, 32], [92, 32], [244, 16], [420, 56]] as [[CGFloat]], id: \.self) { size in
                CompactBattleView(controller: controller).frame(width: size[0], height: size[1]).background(.black)
            }
        }
        try await write(bars, size: CGSize(width: 440, height: 220), to: output.appendingPathComponent("bar-" + name))
        try await write(row, size: CGSize(width: 240, height: 70), to: output.appendingPathComponent(name))
    }

    /// Agents as their hooks report them; the second one waits for an answer.
    @MainActor
    private static func fillAgents(_ controller: NotchController, count: Int, command: String = "npm test") {
        controller.expireAgentSessions(now: .distantFuture)
        let work: [(NotchNotice.Source, String, String, [String: Any], Int)] = [
            (.claude, "boughmate", "Read", ["file_path": "/a/NotchView.swift"], 6),
            (.codex, "invoice-api", "Bash", ["command": command], 0),
            (.claude, "landing-page", "Edit", ["file_path": "/a/Hero.tsx"], 1),
            (.codex, "data-pipeline", "Bash", ["command": "pytest -q"], 0),
            (.claude, "docs", "Write", ["file_path": "/a/README.md"], 0),
            (.claude, "mobile-app-android", "Grep", ["pattern": "LoginViewModel"], 4),
            (.codex, "infra", "Read", ["file_path": "/a/main.tf"], 0),
            (.claude, "blog", "Read", ["file_path": "/a/2026-12-24-a-long-post.md"], 0),
            (.claude, "extra", "Read", ["file_path": "/a/a"], 0), (.codex, "more", "Read", ["file_path": "/a/b"], 0)
        ]
        for (index, (source, project, tool, input, helpers)) in work.prefix(count).enumerated() {
            let session = "agent-\(index)", key = source.rawValue + ":" + session
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: 100 + index, info: ["kind": "UserPromptSubmit", "source": source.rawValue, "session": session, "project": project],
                request: AgentApproval.Request(tool: tool, summary: ""), wait: 60))
            if let activity = AgentActivity(tool: tool, input: input) {
                controller.receiveReport(AgentReport(session: key, step: .using(activity, helper: nil)))
            }
            for helper in 0..<helpers {
                controller.receiveReport(AgentReport(session: key, step: .helperStarted(id: "h\(helper)", name: "Explore")))
                controller.receiveReport(AgentReport(session: key, step: .using(
                    AgentActivity(kind: .search, object: "SaveSlot")!, helper: "h\(helper)")))
            }
            // Codex does not say how much room is left.
            if source == .claude { controller.noteContext(["session": session, "left": "\([72, 0, 9, 0, 46, 17, 0, 100, 0][index])"]) }
            guard index == 1 else { continue }
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: 100 + index, info: ["kind": "PermissionRequest", "source": source.rawValue, "session": session,
                                                "project": project, "id": session + ":\(UUID().uuidString)"],
                request: AgentApproval.Request(tool: tool, summary: input["command"] as? String ?? ""), wait: 60))
        }
    }

    private static func pageWidth(_ tab: NotchTab) -> CGFloat {
        switch tab {
        case .appManager: NotchView.appManagerWidth
        case .timer, .music, .keepAwake: 440
        case .shelf: NotchShelfView.width
        case .mirror: NotchMirrorView.width
        case .devServers: NotchDevServersView.width
        case .status: 520
        case .home, .aiUsage, .calendar: 488
        case .agents: 0
        }
    }

    @MainActor
    private static func pageHeight(_ tab: NotchTab, _ controller: NotchController) -> CGFloat {
        switch tab {
        case .home: NotchHomeView.contentHeight(controller.homeLayout, editing: controller.isEditingHome)
        case .appManager: NotchView.appManagerHeight
        case .timer: NotchTimerView.contentHeight
        case .calendar: NotchCalendarView.contentHeight
        case .keepAwake: NotchKeepAwakeView.contentHeight
        case .shelf: NotchShelfView.contentHeight
        case .mirror: NotchMirrorView.contentHeight
        case .devServers: NotchDevServersView.contentHeight(controller.devServers.servers, width: NotchDevServersView.width)
        case .aiUsage: NotchAIUsageView.contentHeight(
            paceCards: NotchAIUsageView.paceCards(codex: controller.codexSnapshot?.windows ?? [], codexReadAt: controller.codexUsageUpdatedAt,
                                                  claude: controller.claudeUsage, now: .now),
            showsHistory: controller.usageHistorySummary != nil)
        case .agents: NotchQuestView.contentHeight(controller)
        case .status: NotchStatusView.contentHeight(showsFans: controller.fanControl.hasFans)
        case .music: NotchView.playbackHeight(showsLyrics: false)
        }
    }

    /// Pet settings, then every pet in every pose at the size of a collapsed bar.
    @MainActor
    private static func pets(_ controller: NotchController, _ output: URL) async throws {
        controller.settingsCategory = .pet
        try await write(NotchSettingsView(controller: controller), size: CGSize(width: 660, height: 560),
                        to: output.appendingPathComponent("settings-pet.png"))
        print("wrote settings-pet.png")
        let sheet = Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(controller.petCatalog.pets) { pet in
                GridRow {
                    ForEach(pet.poses) { pose in
                        NotchPetView(pet: pet, pose: pose, diameter: 40, theme: controller.backgroundTheme, animates: false,
                                     startsAt: pose == .poke || pose == .cheer ? .now : nil)
                    }
                }
            }
        }
        let columns = CGFloat(NotchPetPose.allCases.count), rows = CGFloat(controller.petCatalog.pets.count)
        try await write(sheet.background(Color.gray), size: CGSize(width: columns * 52, height: rows * 52),
                        to: output.appendingPathComponent("pets.png"))
        print("wrote pets.png")
    }

    /// Draws the view in an off-screen window at twice its size, as on a Retina display.
    @MainActor
    private static func write(_ view: some View, size: CGSize, to file: URL) async throws {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        // Let tasks and timelines settle before drawing.
        try await Task.sleep(for: .seconds(1.2))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                            pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: file)
        window.close()
    }
}
