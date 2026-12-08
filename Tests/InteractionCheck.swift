import AppKit

@main
enum InteractionCheck {
    @MainActor
    static func main() async {
        let app = NSApplication.shared
        guard !NSScreen.screens.isEmpty else {
            print("FAIL InteractionCheck needs access to a macOS desktop")
            exit(1)
        }
        app.setActivationPolicy(.accessory)
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.autoHide = false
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
        check(controller.compactContent == .automatic && controller.resolvedCompactContent == .status &&
              controller.systemStatus.snapshot != nil && controller.showsCompactText,
              "automatic mode defaults to a compact status summary")
        let summaryFrame = panel.frame
        controller.compactDiscEnabled = false
        check(controller.lyrics.connection != .off, "automatic mode detects music without the record")
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":true}"#.utf8))
        check(controller.resolvedCompactContent == .music && controller.showsCompactPlayback &&
              controller.systemStatus.snapshot == nil, "playing music takes priority in automatic mode")
        check(panel.frame.width != summaryFrame.width && panel.frame.maxY == summaryFrame.maxY,
              "preview resizes around the displayed content")
        controller.compactContent = .status
        check(controller.resolvedCompactContent == .status && !controller.showsCompactPlayback &&
              controller.systemStatus.snapshot != nil, "a fixed status preview overrides automatic music priority")
        controller.compactDiscEnabled = true
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":true}"#.utf8))
        let statusWithDisc = panel.frame
        check(controller.showsCompactDisc && controller.resolvedCompactContent == .status &&
              controller.systemStatus.snapshot != nil && statusWithDisc.maxX == summaryFrame.maxX &&
              statusWithDisc.width == summaryFrame.width + controller.compactDiscSpace,
              "fixed status preview keeps its position while the playing disc appears on the left")
        controller.compactStatusHeight = NotchController.compactStatusHeightRange.lowerBound
        let thinStatusHeight = controller.cameraWidth > 0 ? controller.cameraInset : 16
        check(controller.compactDiscDiameter == min(NotchController.compactDiscBackgroundSize, thinStatusHeight) &&
              panel.frame.height == thinStatusHeight &&
              panel.frame.width == controller.collapsedWidth + controller.compactDiscSpace,
              "the detached record scales to the thinnest icon strip")
        controller.resetCompactStatusSize()
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":false}"#.utf8))
        check(!controller.showsCompactDisc && panel.frame == summaryFrame,
              "pausing removes the disc beside fixed status without shifting the summary")
        controller.compactDiscEnabled = false
        controller.compactContent = .automatic
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":true}"#.utf8))
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":false}"#.utf8))
        check(controller.resolvedCompactContent == .status && !controller.showsCompactPlayback &&
              controller.systemStatus.snapshot != nil, "pausing restores the compact status summary")
        controller.setCompactStatusMetric(.disk, enabled: true)
        controller.setCompactStatusMetric(.network, enabled: true)
        check(panel.frame.width >= summaryFrame.width && controller.systemStatus.snapshot?.disk != nil,
              "adding disk and network fits the additional metrics and starts detailed sampling")
        controller.setCompactStatusMetric(.disk, enabled: false)
        controller.setCompactStatusMetric(.network, enabled: false)
        check(panel.frame == summaryFrame && controller.systemStatus.snapshot?.disk == nil,
              "removing detailed metrics restores the original summary size and stops disk sampling")
        controller.compactContent = .none
        check(controller.lyrics.connection == .off && controller.systemStatus.snapshot == nil &&
              !controller.showsCompactText, "no preview stops background sampling when the record is off")
        controller.compactContent = .status
        check(controller.systemStatus.snapshot != nil && controller.showsCompactText && !controller.showsCompactDisc,
              "collapsed Status mode samples without playback")
        controller.compactContent = .none
        check(controller.systemStatus.snapshot == nil, "switching away from collapsed Status stops sampling")
        controller.toggle()
        check(controller.selectedTab == .home && controller.systemStatus.snapshot != nil &&
              controller.lyrics.connection != .off, "default Home starts sources for its cards")
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":true}"#.utf8))
        controller.reconnectPlayback()
        check(controller.lyrics.track == nil, "retrying playback also reconnects the Home music card")
        let homeFrame = panel.frame
        controller.isEditingHome = true
        check(panel.frame.height > homeFrame.height && panel.frame.maxY == homeFrame.maxY,
              "editing shows the entire grid and keeps the panel anchored")
        controller.isEditingHome = false
        check(panel.frame == homeFrame, "leaving edit mode fits the visible rows again")
        var musicCard = controller.homeLayout.cards.first { $0.kind == .music }!
        musicCard.row = HomeLayout.rows - 1
        check(controller.homeLayout.place(musicCard) && panel.frame.height > homeFrame.height,
              "saved cards in the last row expand Home")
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
        controller.lyrics.consume(Data(#"{"type":"connection","state":"helperUnavailable"}"#.utf8))
        let idleFrame = panel.frame
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":0}"#.utf8))
        check(panel.frame.height > idleFrame.height && panel.frame.maxY == idleFrame.maxY,
              "playback expands the idle music page")
        controller.selectedTab = .appManager
        check(panel.frame.height < homeFrame.height, "app manager fits its single row")
        controller.selectedTab = .music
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
        controller.compactContent = .music
        controller.compactMusicPreview = .lyrics
        controller.lyricsEnabled = true
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track without lyrics","duration":120,"elapsed":3,"playing":true}"#.utf8))
        check(controller.lyrics.lyrics == nil && controller.showsCompactPlayback,
              "collapsed playback stays visible without lyrics")
        controller.compactDiscEnabled = true
        controller.compactContent = .none
        check(controller.showsCompactDisc && !controller.showsCompactText, "record-only mode hides text")
        controller.thickness = 12
        check(controller.compactDiscDiameter == 12 && panel.frame.height == controller.cameraInset + 12,
              "record-only mode scales the record to the configured twelve-point thickness")
        controller.thickness = 28
        let recordFrame = panel.frame
        let recordSpace = NotchController.compactDiscBackgroundSize + NotchController.compactDiscGap
        check(recordFrame.width == controller.collapsedWidth + recordSpace,
              "the detached record and its gap fit outside the main panel")
        controller.compactDiscEnabled = false
        check(panel.frame.maxX == recordFrame.maxX && panel.frame.minX == recordFrame.minX + recordSpace,
              "disabling the detached record removes space on the left without shifting the main panel")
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
            controller.settingsLanguage = .english
            check(settings.title == "Boughmate Settings" && settings.isVisible,
                  "switching to English updates the open settings window")
            check(statusItem?.menu?.item(at: 0)?.title == "Settings…" &&
                  statusItem?.menu?.items.last?.title == "Quit Boughmate",
                  "switching to English updates the menu bar")
            controller.settingsLanguage = .traditionalChinese
            check(settings.title == "Boughmate 設定", "switching back restores the Traditional Chinese title")
            check(statusItem?.menu?.item(at: 0)?.title == "設定⋯",
                  "switching back restores the Traditional Chinese menu bar")
            app.sendEvent(mouseDown(in: settings))
            check(controller.isExpanded, "settings click preserves expansion")
            settings.orderOut(nil)
        } else {
            check(false, "menu action opens settings")
        }
        controller.selectedTab = .appManager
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
            let displayName = controller.displayOptions.first { $0.id == id }?.name ?? screen.localizedName
            check(controller.activeDisplayName == displayName, "settings identify the selected display")
            check(NotchController(defaults: defaults).preferredDisplayID == id, "display selection persists")
            controller.compactContent = .status
            let hasCamera = controller.cameraWidth > 0
            func statusHeight(_ rowHeight: CGFloat) -> CGFloat {
                hasCamera ? controller.cameraInset : rowHeight
            }
            check(panel.frame.width == controller.compactStatusLayout.automaticWidth &&
                  panel.frame.height == statusHeight(NotchController.defaultCompactStatusHeight),
                  "status fits beside the physical camera or remains centered on an external display")
            let defaultStatusFrame = panel.frame
            controller.compactStatusWidth = controller.compactStatusWidthRange.lowerBound
            controller.compactStatusHeight = 24
            check(panel.frame.width == controller.compactStatusWidth && panel.frame.width < defaultStatusFrame.width &&
                  panel.frame.height == statusHeight(24) && panel.frame.maxY == defaultStatusFrame.maxY,
                  "status sizing preserves the top edge")
            controller.compactStatusHeight = NotchController.compactStatusHeightRange.lowerBound
            check(panel.frame.width == controller.compactStatusLayout.minimumWidth &&
                  panel.frame.height == statusHeight(16),
                  "the narrowest summary reserves room for its icons")
            controller.setCompactStatusMetric(.network, enabled: true)
            check(controller.compactStatusHeight == 16 && panel.frame.height == statusHeight(16),
                  "adding a metric keeps the chosen thickness")
            controller.setCompactStatusMetric(.network, enabled: false)
            controller.compactStatusHeight = 72
            check(panel.frame.height == statusHeight(72), "row thickness respects the physical notch")
            if hasCamera {
                let baseFrame = panel.frame
                controller.hoverChanged(true)
                try? await Task.sleep(for: .milliseconds(260))
                check(controller.showsSupplementalStatus && !controller.isExpanded &&
                      panel.frame.height == baseFrame.height + controller.compactStatusRevealHeight &&
                      panel.frame.maxY == baseFrame.maxY && panel.frame.midX == baseFrame.midX,
                      "hover adds a supplemental row below the anchored notch")
                controller.hoverChanged(false)
                check(!controller.showsSupplementalStatus && panel.frame == baseFrame,
                      "leaving the panel restores the thin status layout")
            }
            controller.resetCompactStatusSize()
            check(panel.frame == defaultStatusFrame, "summary size reset restores automatic dimensions")
            controller.compactContent = .none
            if controller.cameraWidth > 0 {
                let previousWidth = controller.widthAdjustment
                controller.widthAdjustment = NotchController.widthRange.lowerBound
                controller.compactDiscEnabled = true
                controller.compactContent = .none
                controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Record","duration":60,"elapsed":3}"#.utf8))
                check(panel.frame.width == controller.collapsedWidth + recordSpace &&
                      controller.collapsedWidth >= controller.cameraWidth &&
                      panel.frame.height == controller.cameraInset + controller.thickness,
                      "detached record fits left of the built-in notch without increasing height")
                controller.compactContent = .music
                let narrowMusicFrame = panel.frame
                check(controller.showsCompactMusicBesideCamera &&
                      panel.frame.width >= controller.cameraWidth + 2 * NotchController.minimumCompactMusicSideWidth + recordSpace &&
                      panel.frame.height == max(controller.cameraInset, controller.thickness, NotchController.compactTextHeight),
                      "music preview and detached record fit in a single row")
                controller.widthAdjustment = 0
                check(panel.frame.width > narrowMusicFrame.width && panel.frame.maxY == narrowMusicFrame.maxY &&
                      controller.showsCompactMusicBesideCamera,
                      "music width adjustment changes the actual panel without moving its top edge")
                controller.compactDiscEnabled = false
                check(controller.showsCompactMusicBesideCamera && !controller.showsCompactDisc,
                      "music text stays beside the camera when the disc is hidden")
                controller.compactContent = .none
                controller.widthAdjustment = previousWidth
            }
        }
        app.windows.filter { $0.title == "Boughmate 設定" }.forEach { $0.orderOut(nil) }
        let revealedFrame = panel.frame
        controller.autoHide = true
        controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
        check(controller.isTucked && panel.frame.size == revealedFrame.size &&
              panel.frame.minY == revealedFrame.maxY && panel.frame.minX == revealedFrame.minX,
              "auto-hide slides the unchanged notch above the top edge")
        check(panel.alphaValue == 0, "the tucked notch fades out")
        controller.updateAutoHide(pointer: NSPoint(x: revealedFrame.midX, y: revealedFrame.maxY))
        check(!controller.isTucked && panel.frame == revealedFrame && panel.alphaValue == 1,
              "the pointer pinned to the top edge reveals the notch at its configured size")
        controller.updateAutoHide(pointer: NSPoint(x: panel.frame.midX, y: panel.frame.minY - 4))
        check(!controller.isTucked, "the pointer just below the revealed notch keeps it open")
        controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
        controller.toggle()
        check(controller.isExpanded && !controller.isTucked && panel.frame.height > revealedFrame.height,
              "a tucked notch can still expand")
        controller.toggle()
        controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
        controller.thickness += 1
        check(!controller.isTucked && panel.alphaValue == 1, "changing the size briefly shows the tucked notch")
        controller.thickness -= 1
        controller.autoHide = false
        check(!controller.isTucked && panel.frame == revealedFrame, "turning off auto-hide keeps the notch visible")
        check(NotchController(defaults: defaults).autoHide == false, "auto-hide preference persists")
        let disconnectedID = UUID().uuidString
        controller.preferredDisplayID = disconnectedID
        controller.applicationDidChangeScreenParameters(Notification(name: NSApplication.didChangeScreenParametersNotification))
        check(panel.screen != nil && controller.preferredDisplayID == disconnectedID,
              "missing display has a fallback and retains its selection")
        check(controller.activeDisplayName != nil, "settings identify the fallback display")
        controller.preferredDisplayID = nil
        check(NotchController(defaults: defaults).preferredDisplayID == nil, "automatic selection persists")
        outsideWindow.orderOut(nil)
        panel.orderOut(nil)
        if failures > 0 { exit(1) }
    }
}
