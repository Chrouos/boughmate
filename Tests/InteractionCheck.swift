import AppKit

@main
enum InteractionCheck {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.motion = .off
        controller.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        guard let panel = app.windows.first(where: { $0 is NotchPanel }) else {
            print("FAIL panel missing"); exit(1)
        }
        var failures = 0
        func check(_ passed: Bool, _ name: String) {
            print("\(passed ? "PASS" : "FAIL") \(name)")
            if !passed { failures += 1 }
        }
        let statusItem = Mirror(reflecting: controller).children
            .compactMap { $0.value as? NSStatusItem }.first
        check(statusItem?.button?.image != nil &&
              statusItem?.menu?.items.filter { !$0.isSeparatorItem }.map(\.title) == ["設定⋯", "同步歌詞（LRCLIB）", "結束 Boughmate"] &&
              statusItem?.menu?.item(at: 0)?.target === controller, "status item has Settings and Quit")
        let lyricsItem = statusItem?.menu?.item(at: 1)
        check(lyricsItem?.state == .off && lyricsItem?.action != nil && lyricsItem?.target === controller,
              "status menu offers lyrics with opt-in off")
        if let lyricsItem, let action = lyricsItem.action {
            _ = app.sendAction(action, to: lyricsItem.target, from: lyricsItem)
            check(controller.lyricsEnabled && lyricsItem.state == .on, "lyrics menu enables lyrics")
            _ = app.sendAction(action, to: lyricsItem.target, from: lyricsItem)
            check(!controller.lyricsEnabled && lyricsItem.state == .off, "lyrics menu disables lyrics")
        }
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                      windowNumber: panel.windowNumber, context: nil, characters: "\u{1b}",
                                      charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
        let outsideWindow = NSWindow(contentRect: NSRect(x: 20, y: 20, width: 160, height: 100),
                                     styleMask: [.titled], backing: .buffered, defer: false)
        outsideWindow.orderFrontRegardless()
        func mouseDown(in window: NSWindow) -> NSEvent {
            NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 20, y: 20), modifierFlags: [],
                               timestamp: 0, windowNumber: window.windowNumber, context: nil,
                               eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        check(controller.lyrics.connection != .off, "compact record observes local media without lyric lookup")
        controller.compactDiscEnabled = false
        check(controller.lyrics.connection == .off, "collapsed panel with record and lyrics off leaves media idle")
        controller.compactContent = .cpu
        check(controller.systemStatus.snapshot != nil && controller.showsCompactText && !controller.showsCompactDisc,
              "collapsed CPU mode samples without playback")
        controller.compactContent = .lyrics
        check(controller.systemStatus.snapshot == nil, "switching away from collapsed CPU stops sampling")
        controller.toggle()
        check(controller.selectedTab == .home && controller.systemStatus.snapshot != nil &&
              controller.lyrics.connection != .off, "default Home starts sources for its cards")
        controller.homeLayout.remove(.music)
        check(controller.lyrics.connection == .off, "removing the music card releases its source")
        controller.homeLayout.remove(.cpu)
        controller.homeLayout.remove(.memory)
        check(controller.systemStatus.snapshot == nil, "removing the last status card stops sampling")
        controller.selectedTab = .status
        check(controller.systemStatus.snapshot != nil && controller.lyrics.connection == .off,
              "Status starts sampling and releases the music helper")
        controller.selectedTab = .music
        check(controller.systemStatus.snapshot == nil && controller.lyrics.connection != .off,
              "Music stops status sampling and restores the music helper")
        app.sendEvent(mouseDown(in: panel))
        check(controller.isExpanded, "inside mouse-down leaves expansion to the button")
        app.sendEvent(escape)
        check(!controller.isExpanded, "Escape collapses")
        check(controller.lyrics.connection == .off, "collapsing with lyrics off stops local media")
        controller.selectedTab = .status
        check(controller.systemStatus.snapshot == nil, "collapsed Status does not sample")
        controller.toggle()
        check(controller.systemStatus.snapshot != nil, "reopening Status resumes sampling")
        controller.toggle()
        check(controller.systemStatus.snapshot == nil, "collapsing Status clears the sample")
        controller.selectedTab = .music
        controller.lyricsEnabled = true
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track without lyrics","duration":120,"elapsed":3,"playing":true}"#.utf8))
        check(controller.lyrics.lyrics == nil && controller.showsCompactPlayback,
              "collapsed playback stays visible without lyrics")
        controller.compactDiscEnabled = true
        controller.compactContent = .none
        check(controller.showsCompactDisc && !controller.showsCompactText, "record-only mode hides text")
        if controller.cameraWidth > 0 {
            check(panel.frame.width >= controller.cameraWidth + 2 * NotchController.compactDiscSize,
                  "compact panel reserves visible space beside the physical notch")
        }
        controller.compactContent = .lyrics
        controller.compactDiscEnabled = false
        controller.lyricsEnabled = false
        check(!controller.showsCompactPlayback, "compact playback clears when media observation stops")
        if !controller.isExpanded { controller.toggle() }
        app.sendEvent(mouseDown(in: outsideWindow))
        check(!controller.isExpanded, "outside click collapses")
        if !controller.isExpanded { controller.toggle() }
        if let item = statusItem?.menu?.item(at: 0), let action = item.action {
            _ = app.sendAction(action, to: item.target, from: item)
        }
        if let settings = app.windows.first(where: { $0.title == "Boughmate 設定" }) {
            check(settings.isVisible, "menu action opens settings")
            app.sendEvent(mouseDown(in: settings))
            check(controller.isExpanded, "settings click preserves expansion")
            settings.orderOut(nil)
        } else {
            check(false, "menu action opens settings")
        }
        let expanded = panel.frame
        controller.widthAdjustment = 140
        let expectedWidth = max(320, controller.collapsedWidth + 72)
        check(controller.isExpanded && panel.frame.width == expectedWidth && panel.frame.width > expanded.width,
              "width preserves expansion")
        if !controller.isExpanded { controller.toggle() }
        let initialHeight = panel.frame.height
        controller.thickness = 40
        check(controller.isExpanded && panel.frame.height == initialHeight, "thickness preserves expansion")
        if controller.isExpanded { controller.toggle() }
        check(panel.frame.height == (panel.screen?.safeAreaInsets.top ?? 0) + 40, "thickness applies when collapsed")
        let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[screenNumber] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
                continue
            }
            let id = CFUUIDCreateString(nil, uuid) as String
            controller.preferredDisplayID = id
            check(panel.screen == screen, "selection moves panel to \(screen.localizedName)")
            check(NotchController(defaults: defaults).preferredDisplayID == id, "display selection persists")
            if controller.cameraWidth > 0 {
                let previousWidth = controller.widthAdjustment
                controller.widthAdjustment = NotchController.widthRange.lowerBound
                controller.compactDiscEnabled = true
                controller.compactContent = .none
                controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Record","duration":60,"elapsed":3}"#.utf8))
                check(panel.frame.width >= controller.cameraWidth + 2 * NotchController.compactDiscSize &&
                      panel.frame.height == controller.cameraInset + controller.thickness,
                      "record fits next to the built-in notch without increasing height")
                controller.compactDiscEnabled = false
                controller.compactContent = .lyrics
                controller.widthAdjustment = previousWidth
            }
        }
        let disconnectedID = UUID().uuidString
        controller.preferredDisplayID = disconnectedID
        controller.applicationDidChangeScreenParameters(Notification(name: NSApplication.didChangeScreenParametersNotification))
        check(panel.screen != nil && controller.preferredDisplayID == disconnectedID,
              "missing display has a fallback and retains its selection")
        controller.preferredDisplayID = nil
        check(NotchController(defaults: defaults).preferredDisplayID == nil, "automatic selection persists")
        outsideWindow.orderOut(nil)
        panel.orderOut(nil)
        if failures > 0 { exit(1) }
    }
}
