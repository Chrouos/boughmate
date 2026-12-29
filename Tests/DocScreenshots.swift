import AppKit
import SwiftUI

/// Renders the expanded panel pages used in the README with sample data, so the screenshots can be
/// refreshed without showing anyone's real account, readings or music.
/// Run with `bash Tests/run.sh DocScreenshots`; set BOUGHMATE_DOC_IMAGES to choose the output folder.
@main
enum DocScreenshots {
    @MainActor
    static func main() async throws {
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BOUGHMATE_DOC_IMAGES"] ?? "docs/images")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        // Sample Codex limits come from a stand-in CLI, the same way the Codex check feeds the app server.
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

        let suite = "Boughmate.screenshots." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "onboarding.completed")
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        NSApplication.shared.setActivationPolicy(.accessory)
        let controller = NotchController(defaults: defaults, fanControl: FanControl(hasFans: true))
        controller.settingsLanguage = .english
        controller.motion = .off
        controller.petEnabled = false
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
        // Earlier samples, so the trend charts have a shape.
        let earlier = (0..<24).map { index in
            let wave = sin(Double(index) / 2.4)
            return SystemStatus.Snapshot(
                cpu: 0.28 + 0.12 * wave + (index % 7 == 3 ? 0.15 : 0),
                memory: .init(used: UInt64(13_000_000_000 + 400_000_000 * (1 + wave)), total: 17_179_869_184),
                battery: nil, thermal: .nominal, disk: nil,
                network: .init(download: 9_000 + 6_000 * wave + Double(index % 5) * 2_000,
                               upload: 3_000 - 2_000 * wave))
        }
        controller.systemStatus.display(SystemStatus.Snapshot(
            cpu: 0.25, memory: .init(used: 13_636_000_000, total: 17_179_869_184),
            battery: .init(fraction: 0.85, isCharging: false), thermal: .nominal,
            disk: .init(free: 168_460_000_000, total: 494_380_000_000),
            network: .init(download: 12_400, upload: 3_100),
            fans: [Fan(speed: 2694, minimum: 1200, maximum: 5779), Fan(speed: 2909, minimum: 1200, maximum: 6241)],
            temperature: 58
        ), after: earlier)
        // A track is playing, so the real media helper is never started.
        controller.lyrics.consume(Data(#"""
        {"type":"nowPlaying","title":"Night Walk","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":false}
        """#.utf8))
        await controller.refreshCodexUsage()
        guard controller.codexSnapshot != nil, controller.claudeUsage != nil else {
            print("FAIL sample usage did not load")
            exit(1)
        }

        controller.homeLayout = HomeLayout(cards: [
            .init(kind: .music, column: 0, row: 0, width: 4, height: 3),
            .init(kind: .cpu, column: 4, row: 0, width: 2, height: 1),
            .init(kind: .memory, column: 4, row: 1, width: 2, height: 1),
            .init(kind: .codex, column: 4, row: 2, width: 2, height: 1)
        ])
        controller.toggle()

        let pages: [(NotchTab, NotchBackgroundTheme, CGFloat, CGFloat, String)] = [
            (.home, .classic, 488, NotchHomeView.contentHeight(controller.homeLayout, editing: false), "home.png"),
            (.status, .classic, 520, NotchStatusView.contentHeight(showsFans: controller.fanControl.hasFans), "status.png"),
            (.aiUsage, .snow, 488, NotchAIUsageView.contentHeight(
                paceCards: NotchAIUsageView.paceCards(codex: controller.codexSnapshot?.windows ?? [],
                                                      codexReadAt: controller.codexUsageUpdatedAt,
                                                      claude: controller.claudeUsage, now: .now),
                showsHistory: true), "ai-usage.png")
        ]
        for (tab, theme, width, pageHeight, name) in pages {
            controller.selectedTab = tab
            controller.backgroundTheme = theme
            let size = CGSize(width: width, height: NotchView.headerHeight + pageHeight)
            try await write(NotchView(controller: controller), size: size, to: output.appendingPathComponent(name))
            print("wrote \(name)")
        }
        try await quest(to: output)
        controller.toggle()
        controller.backgroundTheme = .classic
        try await collapsed(controller, to: output)
        exit(0)
    }

    /// Agents at work: one with subagents, two on their own and one that asks. They have a controller of
    /// their own, so none of them shows in the other pictures.
    @MainActor
    private static func quest(to output: URL) async throws {
        let suite = "Boughmate.screenshots." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        let controller = NotchController(defaults: defaults)
        controller.settingsLanguage = .english
        controller.motion = .off
        controller.petEnabled = false
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        controller.approvalHookWaits = { _ in true }
        func step(_ session: String, _ step: AgentReport.Step) {
            controller.receiveReport(AgentReport(session: "claude:" + session, step: step))
        }
        let work: [(String, AgentActivity.Kind, String)] = [("website", .edit, "Login.tsx"), ("docs", .edit, "README.md"),
                                                            ("api", .run, "npm"), ("mobile", .read, "Settings.kt")]
        for (project, kind, object) in work {
            controller.handleAgentEvent(["kind": "UserPromptSubmit", "source": "claude", "session": project, "project": project])
            step(project, .using(AgentActivity(kind: kind, object: object)!, helper: nil))
        }
        for helper in ["a", "b", "c"] { step("mobile", .helperStarted(id: helper, name: "Explore")) }
        controller.receiveApproval(ApprovalServer.Incoming(
            connection: 0, info: ["kind": "PermissionRequest", "source": "claude", "id": "sample:1", "session": "api", "project": "api"],
            request: AgentApproval.Request(tool: "Bash", summary: "npm test"), wait: 60))
        controller.toggle()
        controller.selectedTab = .agents
        let size = CGSize(width: controller.agentsPageWidth, height: NotchView.headerHeight + NotchQuestView.contentHeight(controller))
        try await write(NotchView(controller: controller), size: size, to: output.appendingPathComponent("quest.png"))
        print("wrote quest.png")
        // Close-ups of the same picture for docs/module/quest.md, in its pixels from the top left.
        guard let scene = NSBitmapImageRep(data: try Data(contentsOf: output.appendingPathComponent("quest.png")))?.cgImage else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for (name, area) in [("camp", CGRect(x: 0, y: 180, width: 290, height: 200)), ("fight", CGRect(x: 316, y: 306, width: 204, height: 126)),
                             ("party", CGRect(x: 762, y: 290, width: 398, height: 144)), ("approval", CGRect(x: 946, y: 138, width: 174, height: 154))] {
            guard let part = scene.cropping(to: area), let png = NSBitmapImageRep(cgImage: part).representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            try png.write(to: output.appendingPathComponent("quest-\(name).png"))
        }
        print("wrote quest close-ups")
    }

    /// The collapsed summary, then an approval card under it. Both need the real panel on a screen
    /// with a notch, and it shows there for a few seconds.
    @MainActor
    private static func collapsed(_ controller: NotchController, to output: URL) async throws {
        controller.compactContent = .status
        controller.autoHide = false
        // Only the sample request may show, whatever Claude is doing on this Mac.
        controller.claudeNoticesEnabled = false
        controller.codexNoticesEnabled = true
        controller.approvalHookWaits = { _ in true }
        // In place of this Mac's own calendar, whose next meeting would show in the pictures.
        controller.calendarModel.showSample(CalendarAgenda(events: []))
        controller.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        for display in controller.displayOptions where controller.cameraWidth == 0 {
            controller.preferredDisplayID = display.id
        }
        guard controller.cameraWidth > 0, let panel = NSApp.windows.first(where: { $0 is NotchPanel }),
              let content = panel.contentView else {
            print("SKIP compact.png and notification.png: no screen with a notch")
            return
        }
        controller.lyrics.consume(Data(#"""
        {"type":"nowPlaying","title":"Night Walk","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":true}
        """#.utf8))
        try await Task.sleep(for: .seconds(1.5))
        try draw(content, to: output.appendingPathComponent("compact.png"))
        print("wrote compact.png")

        controller.receiveApproval(ApprovalServer.Incoming(
            connection: 0,
            info: ["kind": "PermissionRequest", "source": "codex", "id": "sample:1", "session": "sample",
                   "project": "boughmate", "folder": "OpenSource/boughmate"],
            request: AgentApproval.Request(tool: "Bash", summary: "bash Tests/run.sh"), wait: 60))
        try await Task.sleep(for: .seconds(1.5))
        guard controller.visiblePendingApproval != nil else {
            print("FAIL the sample request did not show")
            exit(1)
        }
        try draw(content, to: output.appendingPathComponent("notification.png"))
        print("wrote notification.png")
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
        try await Task.sleep(for: .seconds(1.5))
        host.layoutSubtreeIfNeeded()
        try draw(host, to: file)
        window.close()
    }

    @MainActor
    private static func draw(_ view: NSView, to file: URL) throws {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2),
                                            pixelsHigh: Int(view.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: file)
    }
}
