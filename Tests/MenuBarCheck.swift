import AppKit

/// How the collapsed bar gives way to the menu bar icons. Every icon here is made up.
@main
enum MenuBarCheck {
    @MainActor
    static func main() async throws {
        fit()
        reading()
        try await panel()
        print("Menu bar checks passed")
    }

    // MARK: Giving way

    private static func fit() {
        // A 313-point bar with a 39-point pet, whose content needs 261.
        func bar(_ room: CGFloat?, width: CGFloat = 313, beside: CGFloat = 39) -> BarFit {
            BarFit(room: room, width: width, minimum: 261, beside: beside)
        }
        func check(_ fit: BarFit, _ side: BarFit.Side, _ width: CGFloat, _ name: String) {
            precondition(fit.side == side && fit.width == width, "\(name), not \(fit)")
        }
        check(bar(nil), .right, 313, "without icons nothing changes")
        check(bar(195.5), .right, 313, "the pet stays while it just fits")
        check(bar(195), .left, 313, "the pet goes first, and the bar keeps its width")
        check(bar(156.5), .left, 313, "the bar alone just fits")
        check(bar(156), .left, 311, "then the bar gives way by whole points on both sides")
        check(bar(140), .left, 279, "only as far as it has to")
        check(bar(40), .left, 261, "and never below what its content needs")
        check(bar(-300), .left, 261, "not even with icons past the middle")
        check(bar(1000), .right, 313, "much room does not make it wider than the person set it")
        check(bar(100, width: 250), .left, 250, "a width below the minimum stays as it was set")
        check(bar(150, beside: 0), .right, 299, "without a pet the bar gives way at once")
    }

    private static let display = CGRect(x: 0, y: 0, width: 1512, height: 982)

    private static func icon(_ x: CGFloat, width: CGFloat = 38, y: CGFloat = 0, height: CGFloat = 33) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    @MainActor
    private static func reading() {
        func window(_ bounds: CGRect, layer: CGWindowLevelKey = .statusWindow) -> FullScreenDetector.Window {
            FullScreenDetector.Window(ownerPID: 1, layer: Int(CGWindowLevelForKey(layer)), bounds: bounds)
        }
        precondition(MenuBarIcons.frames(in: [window(icon(900)), window(display, layer: .mainMenuWindow), window(icon(700), layer: .normalWindow)])
                     == [icon(900)], "only windows at the icons' own level are icons")

        let icons = MenuBarIcons(), start = Date.now
        func first(_ frames: [CGRect], on display: CGRect = display, after seconds: TimeInterval) -> CGFloat? {
            icons.read = { frames }
            icons.look(at: start + seconds)
            return icons.firstIcon(on: display, rightOf: display.midX)
        }
        precondition(first([], after: 0) == nil, "an empty menu bar leaves all the room")
        // The clock reaches two points past the display, as macOS 26 draws it.
        precondition(first([icon(1366, width: 148)], after: 100) == 1366, "the last icon counts")
        precondition(first([icon(935), icon(973)], after: 200) == 935, "the first one decides")
        precondition(first([icon(640), icon(1000)], after: 300) == 1000, "what is left of the notch does not")
        precondition(first([icon(900, height: 400), icon(920, y: 700), CGRect(x: -3000, y: 0, width: 4200, height: 33)], after: 400) == nil,
                     "neither do panels, windows lower down, or an item wider than the display")
        let beside = CGRect(x: 1512, y: -98, width: 1920, height: 1080)
        precondition(first([icon(2600, y: -98)], after: 500) == nil, "icons on another display leave this one alone")
        precondition(icons.firstIcon(on: beside, rightOf: beside.midX) == 2600, "and count on their own")

        // An icon that is wide every other time.
        precondition(first([icon(935)], after: 1000) == 935)
        let widths = (1...10).map { first([icon($0 % 2 == 0 ? 935 : 980)], after: 1000 + Double($0) * 5) }
        precondition(widths.allSatisfy { $0 == 935 }, "an icon that changes its width does not make the bar flicker")
        precondition(first([icon(900)], after: 1055) == 900, "the bar gives way at once")
        precondition(first([icon(980)], after: 1060) == 900 && first([icon(980)], after: 1066) == 900, "waits before it takes room back")
        precondition(first([icon(980)], after: 1068) == 980, "and then does")
    }

    /// The real controller on this Mac's screen, with a panel that is never shown.
    @MainActor
    private static func panel() async throws {
        let suite = "Boughmate.check." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        precondition(NotchController(defaults: defaults).avoidsMenuBarIcons, "giving way is on at first")
        guard let screen = NSScreen.screens.first else { return print("SKIP placing the bar: this Mac has no display") }
        NSApplication.shared.setActivationPolicy(.prohibited)
        MenuBarIcons.interval = .milliseconds(20)
        MenuBarIcons.settling = [.milliseconds(10)]
        let controller = NotchController(defaults: defaults)
        var icons: [CGRect] = [], reads = 0
        controller.menuBarIcons.read = { reads += 1; return icons }
        controller.devServers.scan = { [] }
        controller.motion = .off
        controller.hidesInFullScreen = false
        controller.compactContent = .status
        controller.keepAwake.turnOn(for: 60)
        defer { controller.keepAwake.turnOff() }
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        controller.panel = panel
        controller.avoidsMenuBarIcons = false
        controller.avoidsMenuBarIcons = true

        let bounds = FullScreenDetector.bounds(of: screen)
        func middle() -> CGFloat { panel.frame.minX + controller.leadingSpace + controller.collapsedWidth / 2 }
        /// Shows the icons, long after the last ones.
        var clock = Date.now
        func show(_ x: CGFloat?) {
            clock += 60
            icons = x.map { [icon($0, y: bounds.minY), icon($0 + 38, y: bounds.minY)] } ?? []
            controller.menuBarIcons.look(at: clock)
            controller.menuBarIcons.onLook()
        }
        show(nil)
        let full = panel.frame, width = controller.collapsedWidth, center = middle(), circles = controller.compactDiscSpace
        precondition(controller.companionSide == .right && circles > 0 && full.maxX == center + width / 2 + controller.petWidth,
                     "with room the pet stands on the right")

        show(full.maxX - 10)
        precondition(controller.companionSide == .left && controller.collapsedWidth == width && middle() == center
                     && panel.frame.maxX == center + width / 2 && panel.frame.width == full.width,
                     "the pet goes to the left, and the bar stays under the notch at its width")
        show(center + width / 2 - 8)
        precondition(controller.companionSide == .left && controller.collapsedWidth < width && middle() == center,
                     "then the bar gets narrower and keeps its middle")
        precondition(panel.frame.maxX <= icons[0].minX - NotchController.menuBarIconGap && panel.frame.maxX > icons[0].minX - 10,
                     "so that it just leaves the icon uncovered")
        precondition(controller.fullCollapsedWidth == width && controller.compactStatusWidth == width, "the width that was set is kept")
        show(center + controller.cameraWidth / 2 + 1)
        precondition(controller.collapsedWidth == controller.compactStatusWidthRange.lowerBound && controller.collapsedWidth >= controller.cameraWidth,
                     "down to the minimum of its content")
        show(nil)
        precondition(panel.frame == full && controller.companionSide == .right, "and back once there is room")
        controller.compactStatusWidth = width - 20
        show(center + width)
        precondition(controller.collapsedWidth == width - 20, "a narrower width of the person's own stays")
        controller.resetCompactStatusSize()

        // The badge that stands in for a pet that is switched off goes the same way.
        controller.petEnabled = false
        controller.claudeNoticesEnabled = true
        controller.handleAgentEvent(["kind": "Stop", "source": "claude", "session": "s", "project": "docs"])
        controller.dismissNotice()
        if controller.noticeWidth > 0 {
            show(panel.frame.maxX - 4)
            precondition(controller.companionSide == .left && panel.frame.maxX == center + width / 2, "the notice badge moves too")
        }
        controller.petEnabled = true
        show(full.maxX - 10)

        func expect(_ looks: Bool, _ name: String) async {
            try? await Task.sleep(for: .milliseconds(30))
            let before = reads
            for _ in 0..<100 where looks && reads < before + 2 { try? await Task.sleep(for: .milliseconds(20)) }
            if !looks { try? await Task.sleep(for: .milliseconds(150)) }
            precondition(looks ? reads >= before + 2 : reads == before, name)
        }
        await expect(true, "a bar in sight looks at the icons")
        controller.toggle()
        precondition(controller.companionSide == .right, "the open panel has its pet on the right")
        await expect(false, "an open panel does not look")
        controller.toggle()
        precondition(controller.companionSide == .left, "and closing it goes back")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenLocked))
        await expect(false, "nor does a locked screen")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenUnlocked))
        await expect(true, "until it is unlocked")
        controller.autoHide = true
        controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
        await expect(false, "nor a bar that is hidden")
        controller.autoHide = false
        await expect(true, "until it comes back")
        controller.avoidsMenuBarIcons = false
        precondition(panel.frame == full && controller.companionSide == .right, "turned off, the bar is as it was set")
        await expect(false, "and nothing is read")
        precondition(!NotchController(defaults: defaults).avoidsMenuBarIcons, "which is remembered")
        controller.devServers.show(to: nil)
    }
}
