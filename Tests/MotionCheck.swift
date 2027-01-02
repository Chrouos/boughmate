import AppKit

@main
enum MotionCheck {
    @MainActor
    static func main() async {
        let app = NSApplication.shared
        guard !NSScreen.screens.isEmpty else {
            print("FAIL MotionCheck needs access to a macOS desktop")
            exit(1)
        }
        app.setActivationPolicy(.accessory)
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "onboarding.completed")
        // A real meeting starting during the run would add its badge beside the bar and move the geometry.
        defaults.set(false, forKey: "calendar.meetingReminder")
        // Checks send many notices; keep them silent.
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        // The pet's column grows with the expanded panel on one side only; these checks follow the
        // panel's own motion, so they leave the pet out. InteractionCheck covers the pet's size.
        defaults.set(false, forKey: "pet.enabled")
        // Agents at work on this Mac must not reach the checks, nor the checks' notices a running app.
        NotchNotice.agentEvent = Notification.Name("Boughmate.check." + UUID().uuidString)
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        // How many icons this Mac has in its menu bar must not decide the bar's width.
        controller.menuBarIcons.read = { [] }
        controller.autoHide = false
        controller.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        guard let panel = app.windows.first(where: { $0 is NotchPanel }) else { exit(1) }
        let collapsed = panel.frame
        controller.toggle()
        let target = controller.shapeSize
        let start = panel.frame
        let hidContentDuringResize = controller.isResizingForToggle
        try? await Task.sleep(for: .milliseconds(95))
        let middle = panel.frame
        try? await Task.sleep(for: .milliseconds(450))
        let end = panel.frame
        let revealedContent = !controller.isResizingForToggle
        print("collapsed \(collapsed), start \(start), middle \(middle), end \(end), target \(target)")
        let widthRange = min(collapsed.width, target.width)...max(collapsed.width, target.width)
        let bounded = widthRange.contains(start.width) && widthRange.contains(middle.width) &&
                      middle.height > collapsed.height && middle.height < target.height && end.size == target
        let anchored = [start, middle, end].allSatisfy {
            abs($0.midX - collapsed.midX) <= 1 && abs($0.maxY - collapsed.maxY) <= 1
        }
        controller.selectedTab = .status
        let tabTarget = controller.shapeSize
        let tabStart = panel.frame
        try? await Task.sleep(for: .milliseconds(75))
        let tabMiddle = panel.frame
        try? await Task.sleep(for: .milliseconds(350))
        print("tab resize \(tabStart) -> \(tabMiddle) -> \(panel.frame), target \(tabTarget)")
        let tabResizeIsSmooth = tabTarget != end.size && tabStart.size != tabTarget &&
            tabMiddle.height > end.height && tabMiddle.height < tabTarget.height &&
            panel.frame.size == tabTarget && !controller.isResizingForToggle &&
            [tabStart, tabMiddle, panel.frame].allSatisfy {
                abs($0.midX - end.midX) <= 1 && abs($0.maxY - end.maxY) <= 1
            }
        controller.selectedTab = .appManager
        try? await Task.sleep(for: .milliseconds(45))
        let beforeTabRedirect = panel.frame
        controller.selectedTab = .status
        let afterTabRedirect = panel.frame
        try? await Task.sleep(for: .milliseconds(350))
        let tabResizeRetargets = abs(beforeTabRedirect.width - afterTabRedirect.width) < 10 &&
            panel.frame.size == tabTarget && abs(panel.frame.midX - end.midX) <= 1 &&
            abs(panel.frame.maxY - end.maxY) <= 1
        print("rapid tab switch \(beforeTabRedirect) -> \(afterTabRedirect) -> \(panel.frame)")
        controller.selectedTab = .home
        try? await Task.sleep(for: .milliseconds(350))
        controller.toggle()
        try? await Task.sleep(for: .milliseconds(50))
        let beforeReverse = panel.frame
        controller.toggle()
        let afterReverse = panel.frame
        try? await Task.sleep(for: .milliseconds(450))
        print("reverse \(beforeReverse) -> \(afterReverse) -> \(panel.frame)")
        let reversed = abs(beforeReverse.width - afterReverse.width) < 10 && panel.frame == end
        controller.toggle()
        try? await Task.sleep(for: .milliseconds(45))
        controller.widthAdjustment = 100
        let resized = controller.shapeSize
        try? await Task.sleep(for: .milliseconds(350))
        let resizeSettled = panel.frame.size == resized
        print("resize during animation: \(panel.frame.size), expected \(resized)")
        let contentMatches = panel.contentView?.bounds.size == resized
        controller.toggle()
        try? await Task.sleep(for: .milliseconds(450))
        controller.motion = .off
        controller.selectedTab = .status
        let tabResizeWithoutMotion = panel.frame.size == controller.shapeSize && !controller.isResizingForToggle
        panel.orderOut(nil)
        let failed = [
            "bounded": bounded, "anchored": anchored, "tabResizeIsSmooth": tabResizeIsSmooth, "tabResizeRetargets": tabResizeRetargets,
            "tabResizeWithoutMotion": tabResizeWithoutMotion, "reversed": reversed, "resizeSettled": resizeSettled,
            "contentMatches": contentMatches, "hidContentDuringResize": hidContentDuringResize, "revealedContent": revealedContent,
            "settled": !controller.isResizingForToggle
        ].filter { !$0.value }.keys.sorted()
        if !failed.isEmpty { print("FAIL \(failed.joined(separator: ", "))"); exit(1) }
    }
}
