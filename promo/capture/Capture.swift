import AppKit
import Metal
import QuartzCore
import SwiftUI

/// Films the app's own views with sample data, off screen, as numbered pictures for the videos.
/// Nothing appears on the desktop and no real account, project or music is read.
/// Run through `capture.sh`; the arguments are the language and the output folder.
@main
enum Capture {
    static let scale: CGFloat = 3
    static let fps = 30.0
    static var output = URL(fileURLWithPath: ".")
    static var isEnglish = false
    static let encoding = OperationQueue()

    final class SharpWindow: NSWindow {
        override var backingScaleFactor: CGFloat { Capture.scale }
    }

    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        isEnglish = arguments[1] == "en"
        output = URL(fileURLWithPath: arguments[2])
        let only = arguments.count > 3 ? Set(arguments[3].split(separator: ",").map(String.init)) : nil
        func wants(_ name: String) -> Bool { only?.contains(name) ?? true }
        encoding.maxConcurrentOperationCount = 8
        NSApplication.shared.setActivationPolicy(.accessory)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        let now = Date.now.timeIntervalSince1970
        let codex = scratch.appendingPathComponent("codex")
        try """
        #!/bin/bash
        read -r initialize
        printf '%s\\n' '{"id":1,"result":{}}'
        read -r initialized; read -r account; read -r limits
        printf '%s\\n' '{"id":2,"result":{"account":{"type":"chatgpt","email":"demo@example.com","planType":"plus"}}}'
        printf '%s\\n' '{"id":3,"result":{"rateLimits":{"primary":{"usedPercent":38,"windowDurationMins":300,"resetsAt":\(Int(now) + 10_300)},"secondary":{"usedPercent":41,"windowDurationMins":10080,"resetsAt":\(Int(now) + 266_000)}}}}'
        """.write(to: codex, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: codex.path)
        setenv("CODEX_CLI_PATH", codex.path, 1)
        let claudeFile = scratch.appendingPathComponent("claude-usage.json")
        try ClaudeUsage.save(ClaudeUsage.Snapshot(updatedAt: .now.addingTimeInterval(-60), windows: [
            AIUsageWindow(usedPercent: 12, windowDurationMins: 300, resetsAt: now + 10_900),
            AIUsageWindow(usedPercent: 45, windowDurationMins: 10_080, resetsAt: now + 252_000)
        ]), at: claudeFile)

        let suite = "Boughmate.screenshots." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "onboarding.completed")
        defaults.set(true, forKey: "notch.systemLyricsEnabled")
        defaults.set(["landing-page": 3, "boughmate": 8, "invoice-api": 5].reduce(into: [String: Int]()) { $0[QuestLevel.key($1.key)] = $1.value },
                     forKey: "quest.wins")
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        // Lines written for this video.
        let lines = isEnglish
            ? ["I walk the long way home tonight", "A little bird keeps me in sight", "And every window learns my name"]
            : ["今晚我繞遠路回家", "有隻小鳥陪著我啊", "每扇窗都記得我"]
        captureLyrics = TimedLyrics((0..<60).map { String(format: "[%02d:%04.1f]", Int(60 + 2.4 * Double($0)) / 60, (60 + 2.4 * Double($0)).truncatingRemainder(dividingBy: 60)) + lines[$0 % 3] }.joined(separator: "\n"))
        let controller = NotchController(defaults: defaults, fanControl: FanControl(hasFans: true, launch: { _, _ in .failed }))
        controller.settingsLanguage = isEnglish ? .english : .traditionalChinese
        controller.petEnabled = false
        controller.sounds.isEnabled = false
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        controller.approvalHookWaits = { _ in true }
        controller.claudeNoticesEnabled = true
        controller.codexNoticesEnabled = true
        controller.claudeUsageFile = claudeFile
        controller.reloadClaudeUsage()
        controller.calendarModel.showSample(CalendarAgenda(events: []))
        let earlier = (0..<25).map { index in
            let wave = sin(Double(index) / 2.4)
            return SystemStatus.Snapshot(
                cpu: 0.28 + 0.12 * wave + (index % 7 == 3 ? 0.15 : 0),
                memory: .init(used: UInt64(9_400_000_000 + 400_000_000 * (1 + wave)), total: 17_179_869_184),
                battery: nil, thermal: .nominal, disk: nil,
                network: .init(download: 1_100_000 + 600_000 * wave + Double(index % 5) * 200_000, upload: 300_000 - 200_000 * wave))
        }
        controller.systemStatus.display(SystemStatus.Snapshot(
            cpu: 0.25, memory: .init(used: 10_136_000_000, total: 17_179_869_184),
            battery: .init(fraction: 0.85, isCharging: false), thermal: .nominal,
            disk: .init(free: 168_460_000_000, total: 494_380_000_000),
            network: .init(download: 1_240_000, upload: 310_000),
            fans: [Fan(speed: 2694, minimum: 1200, maximum: 5779), Fan(speed: 2909, minimum: 1200, maximum: 6241)],
            temperature: 52), after: earlier)
        func play() {
            controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Night Walk","artist":"Boughmate Sessions","duration":211,"elapsed":74,"playing":true}"#.utf8))
        }
        play()
        await controller.refreshCodexUsage()

        // MARK: The collapsed bar, as on a screen with a notch.
        if wants("bar") {
            controller.isCompactTrackPlaying = true
            controller.cameraWidth = 185
            controller.cameraInset = 32
            controller.compactContent = .status
            controller.compactStatusMetrics = [.cpu, .memory]
            controller.collapsedWidth = controller.compactStatusWidth
            let size = CGSize(width: controller.collapsedWidth + controller.compactDiscSpace, height: controller.compactStatusBaseHeight)
            controller.shapeSize = size
            print("bar", size, "disc", controller.compactDiscSpace)
            try await film(NotchView(controller: controller), "bar", size: size, seconds: 2)
            controller.isCompactTrackPlaying = false
            controller.cameraWidth = 0
            controller.cameraInset = 0
        }

        controller.toggle()
        try await Task.sleep(for: .seconds(0.8))
        func page(_ tab: NotchTab, _ name: String, width: CGFloat, height: CGFloat, seconds: Double) async throws {
            guard wants(name) else { return }
            controller.selectedTab = tab
            let size = CGSize(width: width, height: NotchView.headerHeight + height)
            controller.shapeSize = size
            print(name, size)
            try await film(NotchView(controller: controller), name, size: size, seconds: seconds)
        }

        controller.homeLayout = HomeLayout(cards: [
            .init(kind: .music, column: 0, row: 0, width: 4, height: 3),
            .init(kind: .cpu, column: 4, row: 0, width: 2, height: 1),
            .init(kind: .memory, column: 4, row: 1, width: 2, height: 1),
            .init(kind: .codex, column: 4, row: 2, width: 2, height: 1)
        ])
        play()
        try await page(.home, "home", width: 488, height: NotchHomeView.contentHeight(controller.homeLayout, editing: false), seconds: 3)
        play()
        try await page(.music, "music", width: 440, height: NotchView.playbackHeight(showsLyrics: true), seconds: 9)
        try await page(.status, "status", width: 520, height: NotchStatusView.contentHeight(showsFans: true), seconds: 0)
        try await page(.aiUsage, "usage", width: 488, height: NotchAIUsageView.contentHeight(
            paceCards: NotchAIUsageView.paceCards(codex: controller.codexSnapshot?.windows ?? [], codexReadAt: controller.codexUsageUpdatedAt,
                                                  claude: controller.claudeUsage, now: .now)), seconds: 0)
        if wants("timer") { controller.countdown.setDuration(25 * 60); controller.countdown.start(at: .now - 372) }
        try await page(.timer, "timer", width: 440, height: NotchTimerView.contentHeight, seconds: 3)
        controller.countdown.reset()
        if wants("calendar") { controller.calendarModel.showSample(agenda()) }
        try await page(.calendar, "calendar", width: 488, height: NotchCalendarView.contentHeight, seconds: 0)
        controller.calendarModel.showSample(CalendarAgenda(events: []))
        if wants("shelf") { controller.shelf.add(try files(in: scratch)); try await Task.sleep(for: .seconds(1)) }
        try await page(.shelf, "shelf", width: NotchShelfView.width, height: NotchShelfView.contentHeight, seconds: 0)
        controller.shelf.removeAll()

        // MARK: Cards
        if wants("cards") { try await cards(controller) }

        // MARK: Pets
        if wants("pets") {
            for pet in controller.petCatalog.pets {
                for pose in [NotchPetPose.walk, .run, .mail] {
                    try await film(PetArtwork(pet: pet, pose: pose, stands: true).background(.black), "pet-\(pet.id)-\(pose.rawValue)",
                                   size: CGSize(width: 60, height: 60), seconds: 1.5, settle: 0.1)
                }
            }
        }

        // MARK: Quest, filmed in one go while events arrive as hooks would send them.
        if wants("quest") { try await quest(controller) }
        encoding.waitUntilAllOperationsAreFinished()
        defaults.removePersistentDomain(forName: suite)
        exit(0)
    }

    @MainActor
    private static func cards(_ controller: NotchController) async throws {
        var connection = 500
        func ask(_ source: String, _ project: String, _ tool: String, _ input: [String: Any], _ name: String) async throws {
            connection += 1
            let event: [String: Any] = ["hook_event_name": "PermissionRequest", "session_id": name, "tool_name": tool, "tool_input": input]
            let request = AgentApproval.request(from: try! JSONSerialization.data(withJSONObject: event))!
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: connection, info: ["kind": "PermissionRequest", "source": source, "session": name, "id": "\(name):\(connection)",
                                               "project": project], request: request, wait: 60))
            guard let notice = controller.notices.visible, let pending = controller.visiblePendingApproval else { print("FAIL no card", name); exit(1) }
            let size = CGSize(width: controller.approvalCardWidth, height: controller.approvalCardHeight)
            print("card-" + name, size)
            try await film(ApprovalCard(controller: controller, notice: notice, pending: pending, maxWidth: 2000).background(.black),
                           "card-" + name, size: size, seconds: 0)
            controller.answerApproval(notice, allow: true)
            controller.handleAgentEvent(["kind": "Interrupt", "source": source, "session": name])
            controller.expireAgentSessions(now: .distantFuture)
        }
        try await ask("codex", "invoice-api", "Bash", ["command": "npm test"], "command")
        let question: [String: Any] = isEnglish
            ? ["question": "Where should the cache live?", "header": "Cache", "multiSelect": false, "options": [
                ["label": "Memory (Recommended)", "description": "Fastest, and gone when the app quits"],
                ["label": "Disk", "description": "Survives a restart, but needs cleanup"],
                ["label": "No cache", "description": "Read it again every time"]]]
            : ["question": "快取要存在哪裡？", "header": "快取", "multiSelect": false, "options": [
                ["label": "記憶體（建議）", "description": "最快，App 關掉就清空"],
                ["label": "磁碟", "description": "重開後還在，要處理過期和清理"],
                ["label": "不快取", "description": "每次都重新讀取"]]]
        try await ask("claude", "boughmate", "AskUserQuestion", ["questions": [question]], "question")
    }

    @MainActor
    private static func quest(_ controller: NotchController) async throws {
        controller.agentsPageWidth = NotchQuestView.width
        controller.selectedTab = .agents
        func send(_ kind: String, _ source: String, _ project: String, tool: String = "", summary: String = "") {
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: 90, info: ["kind": kind, "source": source, "session": project, "project": project, "id": project + ":" + kind],
                request: AgentApproval.Request(tool: tool, summary: summary), wait: 60))
        }
        func work(_ source: String, _ project: String, _ tool: String, _ input: [String: Any]) {
            controller.receiveReport(AgentReport(session: source + ":" + project, step: .using(AgentActivity(tool: tool, input: input)!, helper: nil)))
        }
        func help(_ index: Int, _ starts: Bool) {
            let id = "h\(index)", key = "claude:boughmate"
            guard starts else { return controller.receiveReport(AgentReport(session: key, step: .helperStopped(id: id))) }
            controller.receiveReport(AgentReport(session: key, step: .helperStarted(id: id, name: "Explore")))
            controller.receiveReport(AgentReport(session: key, step: .using(AgentActivity(kind: .search, object: "SaveSlot")!, helper: id)))
        }
        let field = NotchView.headerHeight + QuestLayout.height
        let size = CGSize(width: NotchQuestView.width, height: field + 76)
        controller.shapeSize = size
        let events: [(Double, () -> Void)] = [
            (0.6, { send("UserPromptSubmit", "claude", "boughmate") }),
            (0.9, { send("UserPromptSubmit", "claude", "landing-page") }),
            (1.2, { work("claude", "landing-page", "Edit", ["file_path": "/a/Hero.tsx"]) }),
            (1.4, { send("UserPromptSubmit", "codex", "invoice-api") }),
            (1.6, { work("claude", "boughmate", "Read", ["file_path": "/a/NotchView.swift"]); (0..<4).forEach { help($0, true) } }),
            (1.8, { work("codex", "invoice-api", "Bash", ["command": "npm test"]) }),
            (7.0, { send("PermissionRequest", "codex", "invoice-api", tool: "Bash", summary: "npm test") }),
            (10.0, { controller.answerApproval(session: "codex:invoice-api", allow: true); work("codex", "invoice-api", "Bash", ["command": "npm test"]) }),
            (11.2, { send("Stop", "claude", "landing-page") }),
            (12.0, { (0..<4).forEach { help($0, false) }; work("claude", "boughmate", "Edit", ["file_path": "/a/NotchView.swift"]) }),
            (13.2, { send("Stop", "claude", "boughmate") })
        ]
        print("quest", size, "field", field, "request", NotchView.headerHeight)
        try await film(NotchView(controller: controller), "quest", size: size, seconds: 17, events: events)
        // The camp once everybody is done.
        controller.expireAgentSessions(now: .distantFuture)
        controller.expireWins(now: .distantFuture)
    }

    private static func agenda() -> CalendarAgenda {
        let now = Date.now
        func event(_ id: String, _ zh: String, _ en: String, in minutes: Double, length: Double, color: Color, link: String? = nil) -> CalendarEvent {
            CalendarEvent(id: id, title: isEnglish ? en : zh, start: now + minutes * 60, end: now + (minutes + length) * 60, color: color,
                          meeting: MeetingLink.find(in: [link]))
        }
        return CalendarAgenda(events: [
            event("standup", "產品週會", "Product sync", in: 4, length: 30, color: .orange, link: "https://us02web.zoom.us/j/123"),
            event("review", "設計審查", "Design review", in: 75, length: 45, color: .blue),
            event("yoga", "瑜伽課", "Yoga class", in: 180, length: 60, color: .green)
        ])
    }

    private static func files(in scratch: URL) throws -> [URL] {
        let folder = scratch.appendingPathComponent("shelf", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let picture = folder.appendingPathComponent(isEnglish ? "bird.png" : "小鳥.png")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "Resources/AppIcon-transparent.png"), to: picture)
        let others = (isEnglish ? ["report.pdf", "notes.txt", "demo.mov"] : ["報告.pdf", "筆記.txt", "demo.mov"]).map(folder.appendingPathComponent)
        for file in others { try Data("sample".utf8).write(to: file) }
        return [picture] + others
    }

    private static func hold(_ root: CALayer, at moment: CFTimeInterval?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.speed = moment == nil ? 1 : 0
        root.timeOffset = moment ?? 0
        CATransaction.commit()
        CATransaction.flush()
    }

    /// Films a view for some seconds at `fps`, or takes one picture when `seconds` is zero.
    @MainActor
    static func film(_ view: some View, _ name: String, size: CGSize, seconds: Double, settle: Double = 0.9,
                     events: [(Double, () -> Void)] = []) async throws {
        let folder = output.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.displayScale, scale))
        host.frame = NSRect(origin: .zero, size: size)
        let window = SharpWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.wantsLayer = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(settle))
        host.layoutSubtreeIfNeeded()
        let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!, layer = host.layer!
        let width = Int(size.width * scale), height = Int(size.height * scale)
        let root = CALayer()
        root.frame = CGRect(x: 0, y: 0, width: width, height: height)
        root.backgroundColor = .black
        root.actions = [kCAOnOrderIn: NSNull(), kCAOnOrderOut: NSNull(), "sublayers": NSNull()]
        func take() {
            guard layer.superlayer !== root else { return }
            layer.removeFromSuperlayer()
            root.addSublayer(layer)
            layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            layer.position = CGPoint(x: root.bounds.width * layer.anchorPoint.x, y: root.bounds.height * layer.anchorPoint.y)
        }
        take()
        let colors = CGColorSpace(name: CGColorSpace.sRGB)!
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = device.makeTexture(descriptor: descriptor)!
        let renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: colors, kCARendererMetalCommandQueue: queue])
        renderer.layer = root
        renderer.bounds = root.bounds
        let start = CACurrentMediaTime() + 0.05
        var waiting = events, late = 0.0
        for index in 0..<max(1, Int(seconds * fps)) {
            let offset = Double(index) / fps, moment = start + offset
            while let next = waiting.first, next.0 <= offset { next.1(); waiting.removeFirst() }
            let wait = moment - CACurrentMediaTime()
            try await Task.sleep(for: .seconds(max(0.002, wait)))
            late = max(late, -wait)
            take()
            hold(root, at: moment)
            if layer.superlayer !== root { take(); hold(root, at: moment) }
            renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            renderer.endFrame()
            let buffer = queue.makeCommandBuffer()!
            buffer.commit()
            await buffer.completed()
            hold(root, at: nil)
            var bytes = Data(count: width * height * 4)
            bytes.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0) }
            let file = folder.appendingPathComponent(String(format: "%04d.png", index))
            encoding.addOperation { [bytes] in
                autoreleasepool {
                    let provider = CGDataProvider(data: bytes as CFData)!
                    let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: colors,
                                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
                    // The rows come out bottom first.
                    let upright = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colors,
                                            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
                    upright.translateBy(x: 0, y: CGFloat(height))
                    upright.scaleBy(x: 1, y: -1)
                    upright.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                    try? NSBitmapImageRep(cgImage: upright.makeImage()!).representation(using: .png, properties: [:])?.write(to: file)
                }
            }
        }
        window.close()
        print("filmed \(name) \(width)x\(height), latest frame \(Int(late * 1000)) ms late")
    }
}
