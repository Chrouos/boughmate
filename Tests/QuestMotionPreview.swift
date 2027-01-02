import AppKit
import Metal
import QuartzCore
import SwiftUI

/// Draws the quest's Core Animation at chosen moments into strips of pictures, one row for each
/// moment, without showing anything on screen. Not part of the default checks.
/// Run with `bash Tests/run.sh QuestMotionPreview`; set BOUGHMATE_PREVIEW_DIR to choose the output folder.
@main
enum QuestMotionPreview {
    @MainActor
    static func main() async throws {
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_DIR"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("boughmate-motion").path)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = "Boughmate.preview." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "onboarding.completed")
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        controller.sounds.isEnabled = false
        controller.readHookState = { _ in .installed }
        controller.refreshHookStates()
        func send(_ kind: String, _ project: String) {
            controller.handleAgentEvent(["kind": kind, "source": "claude", "session": project, "project": project])
        }
        func work(_ project: String, _ kind: AgentActivity.Kind) {
            controller.receiveReport(AgentReport(session: "claude:" + project, step: .using(AgentActivity(kind: kind, object: "a.swift")!, helper: nil)))
        }
        let page = CGSize(width: NotchQuestView.width, height: QuestLayout.height)
        let round = SpriteMotion.round

        /// Seconds of the layers' clock after something that happens now.
        func later(_ seconds: [Double]) -> [CFTimeInterval] {
            let now = CACurrentMediaTime()
            return seconds.map { now + $0 }
        }
        func write(_ name: String, crop: CGRect? = nil, at moments: [CFTimeInterval]) async throws {
            try await film(NotchQuestView(controller: controller), size: page, crop: crop, at: moments, to: output.appendingPathComponent(name))
        }
        func writeBar(_ name: String, at moments: [CFTimeInterval]) async throws {
            try await film(CompactBattleView(controller: controller).background(.black), size: CGSize(width: 260, height: 32),
                           at: moments, to: output.appendingPathComponent(name))
        }
        let whole = CGRect(origin: .zero, size: page)

        // The first thinks by the fire; the second goes past it into the field.
        send("UserPromptSubmit", "lingtype")
        send("UserPromptSubmit", "boughmate")
        try await write("arrival.png", at: later([0, 0.25, 0.5, 0.75, 1, 1.4]))

        // It takes up its sword and leaves the fire.
        work("lingtype", .edit)
        try await write("setting-out.png", at: later([0, 0.2, 0.4, 0.6, 0.8, 1.2]))

        // One alone and a party, through one round of the fight.
        for helper in 0..<4 {
            controller.receiveReport(AgentReport(session: "claude:boughmate", step: .helperStarted(id: "h\(helper)", name: "Explore")))
        }
        try await Task.sleep(for: .seconds(1.2))
        let beat = (CACurrentMediaTime() / round).rounded(.up) * round
        try await write("fight.png", crop: CGRect(x: 130, y: 60, width: 470, height: 104), at: [0, 0.16, 0.3, 0.4, 0.5, 0.6, 0.8].map { beat + $0 * round })

        // Its first win raises its level; the second does not.
        let win = [0.1, 0.26, 0.45, 0.62, 0.75, 1, 1.4, 1.9, 2.4]
        send("Stop", "lingtype")
        try await write("win-level.png", crop: whole, at: later(win + [2.6, 2.9, 3.4]))
        controller.expireWins(now: .distantFuture)
        send("UserPromptSubmit", "lingtype")
        work("lingtype", .run)
        try await Task.sleep(for: .seconds(1.5))
        send("Stop", "lingtype")
        try await write("win.png", crop: whole, at: later(win))
        controller.expireWins(now: .distantFuture)

        // The subagents are back, so the agent is alone with the dragon, and beats it as another starts.
        for helper in 0..<4 { controller.receiveReport(AgentReport(session: "claude:boughmate", step: .helperStopped(id: "h\(helper)"))) }
        work("boughmate", .edit)
        for project in ["api", "docs"] { send("UserPromptSubmit", project); work(project, .read) }
        try await Task.sleep(for: .seconds(1.6))
        for project in ["boughmate", "api"] { send("Stop", project) }
        try await write("win-two.png", crop: whole, at: later(win))
        controller.expireWins(now: .distantFuture)

        // One jumps for its new level at the tent when another comes home, and goes in to make room.
        for project in ["web", "infra"] { send("UserPromptSubmit", project); work(project, .edit) }
        try await Task.sleep(for: .seconds(1.6))
        send("Stop", "web")
        try await Task.sleep(for: .seconds(2))
        send("Stop", "infra")
        try await write("win-next.png", crop: whole, at: later([0.75, 1.4, 1.9, 2.4, 2.5, 2.6, 2.8, 3.4]))
        controller.expireWins(now: .distantFuture)

        // A prompt on the way home turns it around where it is.
        send("UserPromptSubmit", "web")
        work("web", .edit)
        try await Task.sleep(for: .seconds(1.6))
        send("Stop", "web")
        try await Task.sleep(for: .seconds(1.8))
        send("UserPromptSubmit", "web")
        work("web", .edit)
        try await write("turn-back.png", crop: whole, at: later([0, 0.3, 0.6, 0.9, 1.2, 1.6]))
        for project in ["web", "docs"] { send("Interrupt", project) }

        // What only passes by now and then, and the plane an agent sends.
        for event in QuestEvent.allCases {
            // The star is quick and rare: it crosses at the start of every eighth round.
            let cycle = (CACurrentMediaTime() / (8 * round)).rounded(.up) * 8 * round
            let length = event == .shootingStar ? 1 : 2 * round
            try await film(QuestScenery(width: page.width, event: event, moves: true).frame(maxHeight: .infinity, alignment: .top).background(.black),
                           size: page, crop: CGRect(x: 0, y: 0, width: page.width, height: 90),
                           at: stride(from: 0, to: 1, by: 0.1).map { cycle + $0 * length }, to: output.appendingPathComponent("scenery-\(event).png"))
        }
        send("UserPromptSubmit", "docs")
        work("docs", .message)
        try await Task.sleep(for: .seconds(1.2))
        let flight = (CACurrentMediaTime() / round).rounded(.up) * round
        try await write("plane.png", at: stride(from: 0, to: 2, by: 0.2).map { flight + $0 * round })
        work("docs", .edit)
        send("Stop", "docs")
        try await writeBar("bar-win-level.png", at: later(win + [2.9]))
        controller.expireWins(now: .distantFuture)
        send("UserPromptSubmit", "docs")
        work("docs", .edit)
        send("Stop", "docs")
        try await writeBar("bar-win.png", at: later(win))
        defaults.removePersistentDomain(forName: suite)
        exit(0)
    }

    /// Stops the clock of everything in a layer at a moment, or lets it run on.
    private static func hold(_ root: CALayer, at moment: CFTimeInterval?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.speed = moment == nil ? 1 : 0
        root.timeOffset = moment ?? 0
        CATransaction.commit()
        CATransaction.flush()
    }

    /// The renderer shows a layer's present, so each moment is a stop of the outer layer's own clock.
    /// Moments that passed while the view was set up show what its layers did then.
    @MainActor
    static func film(_ view: some View, size: CGSize, crop: CGRect? = nil, at moments: [CFTimeInterval], to file: URL) async throws {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.wantsLayer = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(0.7))
        host.layoutSubtreeIfNeeded()
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let layer = host.layer else {
            print("FAIL QuestMotionPreview needs a graphics device"); exit(1)
        }
        let scale: CGFloat = 2, width = Int(size.width * scale), height = Int(size.height * scale)
        let root = CALayer()
        root.frame = CGRect(x: 0, y: 0, width: width, height: height)
        root.backgroundColor = .black
        root.actions = [kCAOnOrderIn: NSNull(), kCAOnOrderOut: NSNull(), "sublayers": NSNull()]
        // The view stays in its window, since a sprite that leaves one stops moving; only its layer moves.
        // The window takes the layer back now and then.
        func take() {
            guard layer.superlayer !== root else { return }
            layer.removeFromSuperlayer()
            root.addSublayer(layer)
            layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            layer.position = CGPoint(x: root.bounds.width * layer.anchorPoint.x, y: root.bounds.height * layer.anchorPoint.y)
        }
        take()

        let shown = (crop ?? CGRect(origin: .zero, size: size)).applying(CGAffineTransform(scaleX: scale, y: scale))
        let gap = 6, colors = CGColorSpace(name: CGColorSpace.sRGB)!
        let sheet = CGContext(data: nil, width: Int(shown.width), height: (Int(shown.height) + gap) * moments.count, bitsPerComponent: 8,
                              bytesPerRow: 0, space: colors, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        sheet.setFillColor(CGColor(red: 1, green: 0, blue: 1, alpha: 1))
        sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = device.makeTexture(descriptor: descriptor)!
        let renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: colors])
        renderer.layer = root
        renderer.bounds = root.bounds
        for (index, moment) in moments.enumerated() {
            // What SwiftUI changes on the way shows only once its time has come. The clock stands still
            // for the picture alone, since a sprite that joins in reads it.
            let wait = moment - CACurrentMediaTime()
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
            take()
            hold(root, at: moment)
            // Holding the clock lets the window lay out what changed, which can take the layer back.
            if layer.superlayer !== root { take(); hold(root, at: moment) }
            renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            renderer.endFrame()
            let buffer = queue.makeCommandBuffer()!
            buffer.commit()
            await buffer.completed()
            hold(root, at: nil)
            try await Task.sleep(for: .milliseconds(20))
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            let image = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: colors,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.makeImage()!
            // The picture comes out upside down, the same way a bitmap context counts its rows.
            let top = CGFloat(sheet.height - index * (Int(shown.height) + gap))
            sheet.saveGState()
            sheet.clip(to: CGRect(x: 0, y: top - shown.height, width: shown.width, height: shown.height))
            sheet.translateBy(x: -shown.minX, y: top + shown.minY)
            sheet.scaleBy(x: 1, y: -1)
            sheet.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            sheet.restoreGState()
        }
        let png = NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .png, properties: [:])
        try png?.write(to: file)
        print("wrote \(file.lastPathComponent)")
        window.close()
    }
}
