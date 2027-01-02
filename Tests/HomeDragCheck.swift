import AppKit
import SwiftUI

/// Drops a Home card with synthetic mouse events, then follows it frame by frame: it has to go
/// straight to its new cell, or back to its old one, without first jumping somewhere else.
/// Run with `bash Tests/run.sh HomeDragCheck`. The pointer does not move.
@main
enum HomeDragCheck {
    @MainActor
    static func main() async throws {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "onboarding.completed")
        NSApplication.shared.setActivationPolicy(.accessory)
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        controller.homeLayout = HomeLayout(cards: [.init(kind: .cpu, column: 0, row: 0, width: 2, height: 1)])
        controller.isEditingHome = true

        let size = NSSize(width: 488, height: NotchHomeView.contentHeight(controller.homeLayout, editing: true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let view = NSHostingView(rootView: NotchHomeView(controller: controller, status: SystemStatus())
            .frame(width: size.width, height: size.height, alignment: .top).background(.black))
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(600))

        /// Where the card is, from the left edge of its title: the only bright text in the grid.
        func cardX() -> CGFloat? {
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let data = bitmap.bitmapData!, scale = CGFloat(bitmap.pixelsWide) / size.width
            let pixel = bitmap.bitsPerPixel / 8
            for x in 0..<bitmap.pixelsWide {
                for y in Int(48 * scale)..<Int(82 * scale) {
                    let at = data + y * bitmap.bytesPerRow + x * pixel
                    if min(at[0], at[1], at[2]) > 185 { return CGFloat(x) / scale }
                }
            }
            return nil
        }
        func send(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
            window.sendEvent(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: size.height - y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
        }
        func drop(from start: CGFloat, by distance: CGFloat) async throws -> [CGFloat] {
            let y: CGFloat = 65
            send(.leftMouseDown, start, y)
            for step in 1...10 {
                send(.leftMouseDragged, start + distance * CGFloat(step) / 10, y)
                try await Task.sleep(for: .milliseconds(16))
            }
            try await Task.sleep(for: .milliseconds(100))
            var path = [cardX() ?? -1]
            send(.leftMouseUp, start + distance, y)
            let end = ContinuousClock.now + .milliseconds(450)
            while ContinuousClock.now < end {
                path.append(cardX() ?? -1)
                try await Task.sleep(for: .milliseconds(8))
            }
            return path
        }

        func isStraight(_ path: [CGFloat]) -> Bool {
            let ends = min(path[0], path.last!) - 3...max(path[0], path.last!) + 3
            return path.allSatisfy(ends.contains)
        }

        let home = cardX() ?? -1
        // Three columns and a bit to the right, so the card settles back a little to the left.
        let path = try await drop(from: 90, by: 260)
        print("start \(home), drop path \(path.map { Int($0) })")
        let released = path[0]
        guard controller.homeLayout.cards[0].column > 0, released > home + 200 else {
            print("FAIL the drag did not move the card"); exit(1)
        }
        guard isStraight(path) else {
            print("FAIL a dropped card jumps away before it settles"); exit(1)
        }
        print("PASS a dropped card goes straight to its new cell")

        // Less than half a column: the card stays where it was.
        let column = controller.homeLayout.cards[0].column
        let back = try await drop(from: path.last! + 20, by: -25)
        print("small drag path \(back.map { Int($0) })")
        guard controller.homeLayout.cards[0].column == column, back.last == path.last, isStraight(back) else {
            print("FAIL a card dropped near its cell does not return straight to it"); exit(1)
        }
        print("PASS a card dropped near its cell returns straight to it")

        // A widget dragged from the gallery onto the third row stays where it was let go.
        controller.isShowingCardGallery = true
        try await Task.sleep(for: .milliseconds(400))
        let kind = controller.availableHomeKinds[0]
        let height = NotchHomeView.contentHeight(controller.homeLayout, editing: true, gallery: true)
        window.setContentSize(NSSize(width: size.width, height: height))
        view.rootView = NotchHomeView(controller: controller, status: SystemStatus())
            .frame(width: size.width, height: height, alignment: .top).background(.black)
        try await Task.sleep(for: .milliseconds(300))
        func sendTall(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) { send(type, x, y + size.height - height) }
        sendTall(.leftMouseDown, 70, 55)
        for step in 1...10 {
            sendTall(.leftMouseDragged, 70 + 20 * CGFloat(step), 55 + 21 * CGFloat(step))
            try await Task.sleep(for: .milliseconds(16))
        }
        sendTall(.leftMouseUp, 270, 265)
        try await Task.sleep(for: .milliseconds(300))
        guard let landed = controller.homeLayout.cards.first(where: { $0.kind == kind }), landed.row == 2 else {
            print("FAIL a widget dragged from the gallery lands elsewhere: \(controller.homeLayout.cards)"); exit(1)
        }
        print("PASS a widget dragged from the gallery lands where it was let go")
    }
}
