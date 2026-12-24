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
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "onboarding.completed")
        let controller = NotchController(defaults: defaults)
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

        // One alone and a party, through one round of the fight.
        send("UserPromptSubmit", "lingtype")
        work("lingtype", .edit)
        send("UserPromptSubmit", "boughmate")
        for helper in 0..<4 {
            controller.receiveReport(AgentReport(session: "claude:boughmate", step: .helperStarted(id: "h\(helper)", name: "Explore")))
        }
        let beat = (CACurrentMediaTime() / round).rounded(.up) * round
        try await film(NotchQuestView(controller: controller), size: page, crop: CGRect(x: 130, y: 60, width: 470, height: 104),
                       at: [0, 0.16, 0.3, 0.4, 0.5, 0.6, 0.8].map { beat + $0 * round }, to: output.appendingPathComponent("fight.png"))
        exit(0)
    }

    /// The renderer shows a layer's present, so each moment is a shift of the outer layer's own clock.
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
        // The view stays in its window, since a sprite that leaves one stops moving; only its layer moves.
        layer.removeFromSuperlayer()
        root.addSublayer(layer)
        layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        layer.position = CGPoint(x: root.bounds.width * layer.anchorPoint.x, y: root.bounds.height * layer.anchorPoint.y)

        let shown = (crop ?? CGRect(origin: .zero, size: size)).applying(CGAffineTransform(scaleX: scale, y: scale))
        let gap = 6, colors = CGColorSpace(name: CGColorSpace.sRGB)!
        let sheet = CGContext(data: nil, width: Int(shown.width), height: (Int(shown.height) + gap) * moments.count, bitsPerComponent: 8,
                              bytesPerRow: 0, space: colors, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        sheet.setFillColor(CGColor(red: 1, green: 0, blue: 1, alpha: 1))
        sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        for (index, moment) in moments.enumerated() {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .shared
            let texture = device.makeTexture(descriptor: descriptor)!
            let renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: colors])
            renderer.layer = root
            renderer.bounds = root.bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            root.speed = 0
            root.timeOffset = moment
            CATransaction.commit()
            CATransaction.flush()
            renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            renderer.endFrame()
            let buffer = queue.makeCommandBuffer()!
            buffer.commit()
            await buffer.completed()
            try await Task.sleep(for: .milliseconds(60))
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
