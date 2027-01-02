import AppKit
import IOKit.pwr_mgt
import SwiftUI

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
        defaults.set(true, forKey: "onboarding.completed")
        // A real meeting starting during the run would add its badge beside the bar and move the geometry.
        defaults.set(false, forKey: "calendar.meetingReminder")
        // Checks send many notices; keep them silent.
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        // Agents at work on this Mac must not reach the checks, nor the checks' notices a running app.
        NotchNotice.agentEvent = Notification.Name("Boughmate.check." + UUID().uuidString)
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        // How many icons this Mac has in its menu bar must not decide the bar's width.
        controller.menuBarIcons.read = { [] }
        // The AI usage page opens below; it must not read this Mac's own logs.
        let noHistory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        controller.usageHistoryStore = UsageHistoryStore(file: noHistory, claudeLogs: [], codexLogs: [])
        controller.petEnabled = false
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
        let statusItem = controller.statusMenu?.item
        /// The menu as it reads when someone opens it.
        func openMenu() -> [NSMenuItem] {
            guard let menu = statusItem?.menu else { return [] }
            menu.delegate?.menuNeedsUpdate?(menu)
            return menu.items
        }
        func menuItem(_ title: String) -> NSMenuItem? { openMenu().first { $0.title == title } }
        func choose(_ item: NSMenuItem?) {
            guard let item, let action = item.action else { return }
            _ = app.sendAction(action, to: item.target, from: item)
        }
        check(statusItem?.button?.image != nil &&
              openMenu().filter { !$0.isSeparatorItem }.map(\.title) ==
                ["展開面板", "計時器", "保持喚醒", "打開 Boughmate", "設定⋯", "同步歌詞（LRCLIB）", "提示音", "結束 Boughmate"] &&
              menuItem("設定⋯")?.action != nil, "status item has quick actions, Settings and Quit")
        func timerItems() -> [NSMenuItem] { menuItem("計時器")?.submenu?.items ?? [] }
        check(timerItems().filter { !$0.isSeparatorItem }.map(\.title)
              == CountdownTimer.presets.map { "\(Int($0 / 60)) 分" } + ["專注 25 分"],
              "the timer menu offers every preset and a focus while idle")
        choose(timerItems().first { $0.title == "25 分" })
        check(controller.countdown.timer.isRunning && controller.countdown.timer.duration == CountdownTimer.presets.last! &&
              timerItems().map(\.title).dropFirst() == ["暫停", "取消"] && timerItems().first?.isEnabled == false,
              "a preset starts the countdown and the menu turns to pause and cancel")
        choose(timerItems().last)
        check(!controller.countdown.timer.isActive, "cancelling from the menu stops the countdown")
        controller.toggle()
        check(openMenu().first?.title == "收合面板", "the panel item follows the panel")
        controller.toggle()
        await checkKeepAwake(controller, item: { menuItem("保持喚醒") }, choose: choose, check: check)
        controller.open(.mirror)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.post(name: NSWorkspace.screensDidSleepNotification, object: NSWorkspace.shared)
        check(controller.mirror.state == .off, "the mirror turns the camera off while the displays sleep")
        workspace.post(name: NSWorkspace.screensDidWakeNotification, object: NSWorkspace.shared)
        check(controller.mirror.state != .off, "and asks for it again when they wake on the open page")
        // Posting the real lock notification would tell every app on the Mac the screen locked.
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenLocked))
        check(controller.mirror.state == .off, "the mirror turns the camera off while the screen is locked")
        controller.workspaceVisibilityChanged(Notification(name: NotchController.screenUnlocked))
        check(controller.mirror.state != .off, "and asks for it again when it unlocks on the open page")
        controller.toggle()
        controller.selectedTab = .home
        check(menuItem("同步歌詞（LRCLIB）")?.state == .off, "status menu offers lyrics with opt-in off")
        choose(menuItem("同步歌詞（LRCLIB）"))
        check(controller.lyricsEnabled && menuItem("同步歌詞（LRCLIB）")?.state == .on, "lyrics menu enables lyrics")
        choose(menuItem("同步歌詞（LRCLIB）"))
        check(!controller.lyricsEnabled && menuItem("同步歌詞（LRCLIB）")?.state == .off, "lyrics menu disables lyrics")
        choose(menuItem("提示音"))
        check(!controller.sounds.isEnabled && menuItem("提示音")?.state == .off, "sounds menu mutes every sound")
        choose(menuItem("提示音"))
        check(controller.sounds.isEnabled && menuItem("提示音")?.state == .on, "sounds menu brings sounds back")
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
        for theme in NotchBackgroundTheme.allCases {
            controller.backgroundTheme = theme
            try? await Task.sleep(for: .milliseconds(150))
            let point = NSPoint(x: 20, y: panel.frame.height / 2)
            let screenPoint = panel.convertPoint(toScreen: point)
            check(NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0) == panel.windowNumber,
                  "\(theme.rawValue) background receives mouse events")
        }
        controller.backgroundTheme = .classic
        let compactSnow = snowPixels(width: 312, height: 32)
        check(compactSnow.contains(true) && compactSnow == snowPixels(width: 488, height: 222),
              "resizing preserves the position of visible snowflakes")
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
        check(controller.compactDiscDiameter == min(NotchController.compactSideMaximum, thinStatusHeight) &&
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
        // The disk answers after the sample, off the main thread.
        for _ in 0..<50 where controller.systemStatus.snapshot?.disk == nil { try? await Task.sleep(for: .milliseconds(20)) }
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
        // An empty cell, and the space beside Undo.
        for point in [NSPoint(x: panel.frame.width - 60, y: 40), NSPoint(x: panel.frame.width / 2 - 60, y: panel.frame.height - controller.cameraInset - NotchView.headerHeight - 14)] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                panel.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                   timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                                                   context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
                try? await Task.sleep(for: .milliseconds(50))
            }
            check(controller.isExpanded && controller.isEditingHome, "a click beside the cards while editing keeps the panel open")
        }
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
        if controller.fanControl.hasFans {
            controller.homeLayout.add(.fans)
            // The fans answer after the sample, off the main thread.
            for _ in 0..<50 where controller.systemStatus.snapshot?.fans.isEmpty != false { try? await Task.sleep(for: .milliseconds(20)) }
            check(controller.systemStatus.snapshot?.fans.isEmpty == false, "the fans card reads the fans")
            controller.homeLayout.remove(.fans)
            check(controller.systemStatus.snapshot == nil, "removing the fans card stops reading them")
        }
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
        check(panel.frame.height == controller.cameraInset + NotchView.headerHeight + NotchView.appManagerHeight &&
              NotchView.appManagerHeight > 2 * 84, "app manager grows to fit every row of tiles")
        let managerFrame = panel.frame
        controller.selectedTab = .aiUsage
        check(panel.frame.height != managerFrame.height && panel.frame.maxY == managerFrame.maxY,
              "AI Usage opens as a separate page and preserves the top edge")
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
        choose(menuItem("設定⋯"))
        if let settings = app.windows.first(where: { $0.title == "Boughmate" }) {
            check(settings.isVisible, "menu action opens settings")
            controller.settingsLanguage = .english
            check(NSApp.mainMenu?.items.map(\.title) == ["Boughmate", "Edit", "Window"] && settings.isVisible,
                  "switching to English updates the app's menus while the window is open")
            check(NSApp.activationPolicy() == .regular, "the open window makes Boughmate an ordinary app")
            check(openMenu().first?.title == "Collapse Panel" && menuItem("Settings…") != nil &&
                  openMenu().last?.title == "Quit Boughmate",
                  "switching to English updates the menu bar")
            controller.settingsLanguage = .traditionalChinese
            check(NSApp.mainMenu?.items.last?.title == "視窗", "switching back restores the Traditional Chinese menus")
            controller.showReport()
            check(controller.settingsCategory == .overview, "a report opens in the same window")
            controller.showSettings()
            check(controller.settingsCategory == .general, "Settings leaves the reports for a settings page")
            check(menuItem("設定⋯") != nil,
                  "switching back restores the Traditional Chinese menu bar")
            app.sendEvent(mouseDown(in: settings))
            check(controller.isExpanded, "settings click preserves expansion")
            settings.close()
            check(NSApp.activationPolicy() == .accessory, "closing the window takes Boughmate out of the Dock")
        } else {
            check(false, "menu action opens settings")
        }
        controller.selectedTab = .appManager
        let expanded = panel.frame
        controller.widthAdjustment = NotchController.widthRange.upperBound
        // On a notched display the widest bar outgrows App Manager's page, so the panel widens; on
        // a display without a notch the bar stays narrower than the page and the panel keeps the
        // page's width. Either way it stays expanded at the width the bar now asks for.
        let expectedWidth = max(NotchView.appManagerWidth, controller.collapsedWidth + 72)
        check(controller.isExpanded && panel.frame.width == expectedWidth && panel.frame.width >= expanded.width,
              "width preserves expansion")
        controller.widthAdjustment = 140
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
            func checkCompletionFits(_ size: String) {
                let base = panel.frame
                controller.testNotice()
                check(controller.showsCompletionNotice && controller.noticeBannerSpace == 0 && controller.noticeWidth > 0 &&
                      panel.frame.minX == base.minX && panel.frame.maxY == base.maxY &&
                      panel.frame.height == base.height &&
                      panel.frame.minX >= screen.frame.minX && panel.frame.maxX <= screen.frame.maxX,
                      "the notification owl fits beside the notch on \(screen.localizedName) at \(size) size")
                controller.openNotice()
                controller.openNotice()
            }
            check(panel.frame.width == controller.compactStatusLayout.automaticWidth &&
                  panel.frame.height == statusHeight(NotchController.defaultCompactStatusHeight),
                  "status fits beside the physical camera or remains centered on an external display")
            let defaultStatusFrame = panel.frame
            checkCompletionFits("default")
            controller.compactStatusWidth = controller.compactStatusWidthRange.lowerBound
            controller.compactStatusHeight = 24
            check(panel.frame.width == controller.compactStatusWidth && panel.frame.width < defaultStatusFrame.width &&
                  panel.frame.height == statusHeight(24) && panel.frame.maxY == defaultStatusFrame.maxY,
                  "status sizing preserves the top edge")
            controller.compactStatusHeight = NotchController.compactStatusHeightRange.lowerBound
            check(panel.frame.width == controller.compactStatusLayout.minimumWidth &&
                  panel.frame.height == statusHeight(16),
                  "the narrowest summary reserves room for its icons")
            checkCompletionFits("minimum")
            controller.setCompactStatusMetric(.network, enabled: true)
            check(controller.compactStatusHeight == 16 && panel.frame.height == statusHeight(16),
                  "adding a metric keeps the chosen thickness")
            controller.setCompactStatusMetric(.network, enabled: false)
            controller.compactStatusHeight = 72
            check(panel.frame.height == statusHeight(72), "row thickness respects the physical notch")
            checkCompletionFits("large")
            if hasCamera {
                let baseFrame = panel.frame
                controller.hoverChanged(true)
                for _ in 0..<200 where !controller.showsSupplementalStatus {
                    try? await Task.sleep(for: .milliseconds(25))
                }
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
            controller.compactStatusHeight = NotchController.compactStatusHeightRange.lowerBound
            let compactWithoutPet = panel.frame
            controller.petEnabled = true
            let expected = max(controller.compactStatusBaseHeight, NotchController.petSizeRange.lowerBound)
            check(controller.petDiameter == expected &&
                  controller.petBottomSpace == max(0, expected - compactWithoutPet.height) &&
                  panel.frame.height == max(compactWithoutPet.height, expected) &&
                  panel.frame.minX == compactWithoutPet.minX && panel.frame.maxY == compactWithoutPet.maxY,
                  "the pet keeps a recognisable minimum on the thinnest row on \(screen.localizedName)")
            if controller.cameraWidth == 0 {
                for height: CGFloat in [30, 44, 60, 72] {
                    controller.compactStatusHeight = height
                    let size = min(NotchController.petSizeRange.upperBound, height)
                    check(controller.petDiameter == size && controller.petBottomSpace == 0 &&
                          controller.compactDiscDiameter == min(NotchController.compactSideMaximum, height),
                          "pet and record follow a \(height)-point bar on \(screen.localizedName)")
                }
            }
            controller.resetCompactStatusSize()
            check(controller.petDiameter == max(controller.compactStatusBaseHeight, NotchController.petSizeRange.lowerBound) &&
                  controller.petBottomSpace == 0,
                  "the pet fills the default status row on \(screen.localizedName) without hanging below it")
            // The body is the panel without the pet's column: it stays under the notch while the pet grows.
            func bodyMidX() -> CGFloat {
                (panel.frame.minX + controller.compactDiscSpace + panel.frame.maxX - controller.petWidth - controller.noticeWidth) / 2
            }
            let restingPet = controller.petDiameter
            let restingBody = bodyMidX()
            controller.toggle()
            let expandedPet = controller.petDiameter
            check(controller.isExpanded && expandedPet > restingPet &&
                  expandedPet <= NotchController.expandedPetMaximum && abs(bodyMidX() - restingBody) <= 1,
                  "the pet grows with the expanded panel on \(screen.localizedName) while the panel stays under the notch")
            controller.toggle()
            check(!controller.isExpanded && controller.petDiameter == restingPet && abs(bodyMidX() - restingBody) <= 1,
                  "the pet returns to the bar's size when the panel collapses on \(screen.localizedName)")
            controller.petEnabled = false
            controller.resetCompactStatusSize()
            controller.compactContent = .none
            if controller.cameraWidth > 0 {
                let previousWidth = controller.widthAdjustment
                controller.widthAdjustment = NotchController.widthRange.lowerBound
                controller.compactDiscEnabled = true
                controller.compactContent = .none
                controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Record","duration":60,"elapsed":3}"#.utf8))
                check(panel.frame.width == controller.collapsedWidth + controller.compactDiscSpace &&
                      controller.compactDiscDiameter == min(NotchController.compactSideMaximum, controller.thickness) &&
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
                controller.lyrics.consume(Data(#"{"type":"connection","state":"helperUnavailable"}"#.utf8))
                check(!controller.showsCompactMusicText && panel.frame.height == controller.cameraInset,
                      "with nothing to play the music bar is no taller than the built-in notch")
                controller.compactContent = .none
                controller.widthAdjustment = previousWidth
            }
        }
        app.windows.filter { $0.title == "Boughmate" }.forEach { $0.orderOut(nil) }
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
        let beforeNotice = panel.frame
        controller.testNotice(kind: .approval)
        check(controller.lastAgentEventDates.isEmpty,
              "a built-in preview does not count as a hook event")
        controller.dismissNotice()
        controller.codexNoticesEnabled = true
        NotchNotice.postEvent(from: .codex, input: Data(
            #"{"hook_event_name":"PermissionRequest","session_id":"interaction","turn_id":"approval"}"#.utf8
        ))
        for _ in 0..<40 {
            if controller.notices.visible?.id == "interaction:approval" { break }
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.visible?.id == "interaction:approval" && controller.noticeBannerSpace == 0 &&
              controller.noticeWidth > 0 && controller.lastAgentEventDates[.codex] != nil,
              "the Codex PermissionRequest event shows the notification owl")
        let approvalWidth = controller.noticeWidth
        let stopEvent = Data(#"{"hook_event_name":"Stop","session_id":"interaction","turn_id":"1"}"#.utf8)
        if let hookBinary = ProcessInfo.processInfo.environment["BOUGHMATE_TEST_HOOK_BINARY"] {
            let hook = Process()
            let input = Pipe()
            hook.executableURL = URL(fileURLWithPath: hookBinary)
            hook.arguments = ["--codex-notify"]
            hook.standardInput = input
            hook.standardOutput = FileHandle.nullDevice
            do {
                try hook.run()
                try input.fileHandleForWriting.write(contentsOf: stopEvent)
                try input.fileHandleForWriting.close()
            } catch {
                check(false, "the Boughmate binary accepts Stop events through stdin")
            }
        } else {
            NotchNotice.postEvent(from: .codex, input: stopEvent)
        }
        for _ in 0..<40 {
            if controller.notices.visible?.kind == .reply { break }
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.visible?.id == "interaction:1" &&
              controller.notices.visible?.kind == .reply && controller.noticeWidth > 0,
              "a new Codex event immediately replaces an alert from another turn")
        check(controller.lastAgentEventDates[.codex] != nil && controller.lastAgentEventDates[.claude] == nil,
              "Settings records which source sent the hook event")
        // The finished turn is celebrated in the circle left of the bar. Without it only the owl is left.
        controller.expireWins(now: .distantFuture)
        check(panel.frame.minX == beforeNotice.minX && panel.frame.maxY == beforeNotice.maxY &&
              panel.frame.height == beforeNotice.height && controller.noticeBannerSpace == 0,
              "the owl appears without moving or raising the compact notch")
        check(controller.noticeWidth == approvalWidth && controller.showsCompletionNotice,
              "completion uses the same owl as approval")
        controller.openNotice()
        for size in [NotchController.noticeSizeRange.lowerBound, 40, NotchController.noticeSizeRange.upperBound] {
            controller.noticeSize = size
            check(panel.frame.height == beforeNotice.height + size + 10 + NotchController.noticeBannerGap &&
                  panel.frame.maxY == beforeNotice.maxY && panel.frame.midX == beforeNotice.midX,
                  "notification size \(size) resizes the banner without moving the top edge or centre")
        }
        controller.noticeSize = NotchController.defaultNoticeSize
        controller.dismissNotice()
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Stop","session_id":"interaction","turn_id":"unread"}"#.utf8))
        for _ in 0..<200 where controller.notices.visible == nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
        try? await Task.sleep(for: .seconds(NotchController.noticeDisplayDuration))
        for _ in 0..<200 where controller.notices.unread == nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.visible == nil && controller.notices.unread?.id == "interaction:unread" &&
              controller.noticeWidth > 0 && controller.noticeBannerSpace == 0 && !controller.showsCompletionNotice &&
              panel.frame.height == beforeNotice.height,
              "the owl stays visible after the notification becomes unread")
        controller.openNotice()
        check(controller.notices.isReviewing && controller.notices.unread == nil &&
              controller.notices.visible?.id == "interaction:unread" && controller.noticeBannerSpace > 0,
              "clicking the owl opens the unread notification and clears unread")
        controller.toggle()
        check(controller.isExpanded, "the panel opens while reviewing a notice")
        controller.testNotice()
        check(controller.noticeWidth > 0 && controller.showsCompletionNotice,
              "an incoming completion appears beside the expanded panel")
        let regularNoticeWidth = controller.noticeWidth
        let topEdgeWithNotice = panel.frame.maxY
        controller.noticeSize = NotchController.noticeSizeRange.lowerBound
        let smallNoticeWidth = controller.noticeWidth
        controller.noticeSize = NotchController.noticeSizeRange.upperBound
        check(smallNoticeWidth < regularNoticeWidth && regularNoticeWidth < controller.noticeWidth &&
              panel.frame.maxY == topEdgeWithNotice,
              "changing notice sizes updates the displayed badge without moving the top edge")
        controller.noticeSize = NotchController.defaultNoticeSize
        try? await Task.sleep(for: .seconds(NotchController.noticeDisplayDuration))
        for _ in 0..<200 where controller.notices.unread == nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.visible == nil && controller.notices.unread != nil && controller.noticeWidth > 0,
              "the unread badge remains beside the expanded panel")
        controller.toggle()
        check(controller.noticeWidth > 0, "collapsing shows the waiting notice")
        controller.openNotice()
        check(controller.notices.isReviewing, "clicking the badge opens the summary")
        controller.openNotice()
        check(controller.noticeWidth == 0 && controller.noticeBannerSpace == 0 &&
              controller.notices.visible == nil && controller.notices.unread == nil,
              "clicking the summary again immediately dismisses it")
        controller.testNotice(source: .claude)
        check(controller.notices.visible?.source == .claude &&
              controller.noticeWidth > 0 && controller.noticeBannerSpace == 0, "Claude notices use the same notification owl")
        controller.openNotice()
        controller.dismissNotice()
        check(controller.notices.visible == nil && controller.notices.unread == nil && controller.noticeBannerSpace == 0,
              "clicking the banner dismisses it without leaving an unread badge")
        controller.testNotice()
        controller.openNotice()
        try? await Task.sleep(for: .seconds(2))
        for _ in 0..<200 where controller.notices.visible != nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.noticeWidth == 0 && controller.noticeBannerSpace == 0 &&
              controller.notices.visible == nil && controller.notices.unread == nil,
              "a reviewed summary closes automatically after two seconds")
        controller.motion = .standard
        controller.testNotice()
        controller.openNotice()
        let reviewSpace = controller.noticeBannerSpace
        controller.openNotice()
        check(controller.notices.visible == nil && controller.closingNotice != nil &&
              reviewSpace > 0 && controller.noticeBannerSpace == reviewSpace,
              "the banner keeps its space during the exit animation")
        try? await Task.sleep(for: .milliseconds(350))
        check(controller.closingNotice == nil && controller.noticeBannerSpace == 0,
              "the window releases the banner space after the exit animation")
        controller.testNotice()
        controller.openNotice()
        controller.openNotice()
        controller.testNotice(kind: .approval)
        check(controller.closingNotice == nil && controller.notices.visible?.kind == .approval,
              "a new notice interrupts the previous summary exit")
        controller.dismissNotice()
        controller.motion = .off
        controller.petEnabled = true
        let petWidth = controller.petWidth
        check(petWidth > 0 && controller.noticeWidth == 0, "the pet has space while resting with no unread notices")
        controller.testNotice()
        check(controller.petWidth == petWidth && controller.noticeWidth == 0 && controller.noticeBannerSpace == 0,
              "a new notice reaches the pet without adding a second badge or opening the banner")
        controller.automaticNoticeBanner = true
        check(controller.petWidth == petWidth && controller.noticeBannerSpace > 0,
              "the automatic banner can be enabled independently of the pet")
        controller.automaticNoticeBanner = false
        controller.openNotice()
        check(controller.petWidth == petWidth && controller.noticeBannerSpace > 0,
              "opening a notice preserves the pet next to the detail banner")
        controller.dismissNotice()
        controller.toggle()
        let expandedFrame = panel.frame
        controller.testNotice()
        check(controller.isExpanded && panel.frame == expandedFrame, "mail reaches the expanded pet without resizing the panel")
        controller.openNotice()
        check(controller.noticeWidth == 0 && controller.noticeBannerSpace > 0 &&
              panel.frame.minX == expandedFrame.minX && panel.frame.width == expandedFrame.width &&
              panel.frame.maxY == expandedFrame.maxY &&
              panel.frame.height == expandedFrame.height + controller.noticeBannerSpace,
              "opening mail beside the expanded panel shows the banner below it and leaves the pet in place")
        controller.dismissNotice()
        check(panel.frame == expandedFrame, "closing the banner restores the expanded panel")
        controller.toggle()
        await checkMeetingBanner(controller, check: check)
        await checkTimerBanner(controller, check: check)
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"pet-work"}"#.utf8))
        for _ in 0..<200 where controller.activeAgentSessions.isEmpty {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.activeAgentSessions.contains("codex:pet-work") && controller.notices.visible == nil,
              "a prompt starts pet activity without posting a notice")
        let agentSpace = controller.compactDiscSpace
        check(controller.showsCompactAgents && agentSpace > 0, "an agent at work shows a circle beside the collapsed bar")
        controller.compactAgentsEnabled = false
        check(!controller.showsCompactAgents && controller.compactDiscSpace < agentSpace,
              "turning the circle off gives its space back")
        controller.compactAgentsEnabled = true
        let previousContent = controller.compactContent
        controller.compactContent = .automatic
        check(controller.showsCompactBattle && controller.showsCompactText && !controller.showsCompactAgentCircle &&
              controller.systemStatus.snapshot == nil, "in automatic mode the fight takes the bar and the readings behind it stop")
        let previousDisc = controller.compactDiscEnabled
        controller.compactDiscEnabled = true
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":true}"#.utf8))
        check(controller.showsCompactBattle && controller.showsCompactDisc, "music gives the bar to the fight and keeps its record on the left")
        controller.compactAgentsEnabled = false
        check(controller.resolvedCompactContent == .music, "music has the bar back once nobody works")
        controller.compactAgentsEnabled = true
        controller.lyrics.consume(Data(#"{"type":"nowPlaying","title":"Track","duration":120,"elapsed":3,"playing":false}"#.utf8))
        controller.compactDiscEnabled = previousDisc
        controller.compactAgentsEnabled = false
        check(!controller.showsCompactBattle && controller.showsStatusSummary && controller.systemStatus.snapshot != nil,
              "without it the bar goes back to the readings")
        controller.compactContent = .agents
        check(controller.showsCompactBattle && controller.showsCompactText && controller.systemStatus.snapshot == nil,
              "chosen by name, the quest holds the bar")
        controller.compactBattleWidth = controller.compactBattleWidthRange.lowerBound
        check(controller.collapsedWidth == controller.compactBattleWidthRange.lowerBound, "and its width follows the setting")
        controller.resetCompactStatusSize()
        controller.compactAgentsEnabled = true
        controller.compactContent = previousContent
        for kind in ["UserPromptSubmit", "Stop"] {
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: -1, info: ["kind": kind, "source": "codex", "session": "level", "project": "level"],
                request: AgentApproval.Request(tool: "", summary: ""), wait: 1))
        }
        check(controller.levelUp?.level == 2 && controller.compactDiscSpace == agentSpace, "a new level shows in the same circle")
        // Two names that pick the same animal when nobody has it, however many animals there are.
        let twin = (1...).lazy.map { "project-\($0)" }.first { QuestAnimal.pick(for: $0) == QuestAnimal.pick(for: "boughmate") }!
        for project in ["boughmate", twin] {
            for kind in ["UserPromptSubmit", "Stop"] {
                controller.receiveApproval(ApprovalServer.Incoming(
                    connection: -1, info: ["kind": kind, "source": "codex", "session": project, "project": project],
                    request: AgentApproval.Request(tool: "", summary: ""), wait: 1))
            }
        }
        check(Set(controller.restingAgents.suffix(2).map(\.animal)).count == 2, "projects that never work together still get their own animals")
        for _ in 0..<240 where controller.levelUp != nil { try? await Task.sleep(for: .milliseconds(25)) }
        check(controller.levelUp == nil && controller.compactDiscSpace == agentSpace, "and leaves the circle to whoever still works")
        controller.expireAgentSessions(now: .now.addingTimeInterval(60))
        check(controller.activeAgentSessions.contains("codex:pet-work"), "a recent session keeps the pet active")
        controller.expireAgentSessions(now: .now.addingTimeInterval(NotchController.agentSessionTimeout))
        check(controller.activeAgentSessions.isEmpty, "a session with no end event stops pet activity after the timeout")
        controller.autoHide = true
        func turn(_ kind: String) {
            controller.receiveApproval(ApprovalServer.Incoming(
                connection: -1, info: ["kind": kind, "source": "codex", "session": "tucked", "project": "tucked"],
                request: AgentApproval.Request(tool: "", summary: ""), wait: 1))
        }
        func tuck() { controller.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true) }
        turn("UserPromptSubmit")
        turn("Stop")
        tuck()
        check(controller.levelUp != nil && controller.isTucked, "the bar tucks away during a celebration")
        controller.expireWins(now: .distantFuture)
        check(controller.isTucked, "and its end does not bring it back out")
        controller.autoHide = false
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"pet-work"}"#.utf8))
        for _ in 0..<200 where controller.activeAgentSessions.isEmpty {
            try? await Task.sleep(for: .milliseconds(25))
        }
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Interrupt","session_id":"pet-work"}"#.utf8))
        for _ in 0..<200 where !controller.activeAgentSessions.isEmpty {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.activeAgentSessions.isEmpty, "interrupting a turn stops pet activity")

        // An approval stays past the reply lifetime and the sessions list shows who asked.
        controller.dismissNotice()
        NotchNotice.postEvent(from: .codex, input: Data(
            #"{"hook_event_name":"UserPromptSubmit","session_id":"away","cwd":"/tmp/away-project"}"#.utf8))
        NotchNotice.postEvent(from: .codex, input: Data(
            #"{"hook_event_name":"PermissionRequest","session_id":"away","turn_id":"t1","cwd":"/tmp/away-project"}"#.utf8))
        for _ in 0..<200 where controller.notices.current?.id != "away:t1" {
            try? await Task.sleep(for: .milliseconds(25))
        }
        let asking = controller.agentSessions["codex:away"]
        check(asking?.state == .askedForApproval && asking?.project == "away-project" &&
              controller.notices.current?.kind == .approval,
              "an approval marks its session and names the project the prompt came from")
        check(asking?.appID == AgentApp.launching() && controller.notices.current?.appID == AgentApp.launching(),
              "the session and the notice carry the app the agent runs in")
        check(!controller.switchToAgent(appID: "com.example.not-installed"), "an app that is not open is not switched to")
        var later = controller.notices
        later.forget(arrivedThrough: .now.addingTimeInterval(NotchController.noticeLifetime))
        check(later.current?.id == "away:t1", "the approval outlives the reply lifetime")
        controller.readHookState = { _ in .installed }
        controller.open(.agents)
        let agentsHeight = { controller.cameraInset + NotchView.headerHeight + NotchQuestView.contentHeight(controller) }
        check(controller.shapeSize.height == agentsHeight(), "the quest page opens at its field's height")
        let listedHeight = controller.shapeSize.height
        controller.showsQuestLog = true
        check(controller.questLog.shown() != nil && controller.shapeSize.height == agentsHeight() && controller.shapeSize.height > listedHeight,
              "the week's log opens below the field while an agent works")
        controller.selectedTab = .home
        check(!controller.showsQuestLog, "leaving the page closes the log")
        controller.selectedTab = .agents
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Interrupt","session_id":"away"}"#.utf8))
        for _ in 0..<200 where controller.agentSessions["codex:away"] != nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.agentSessions.isEmpty && controller.notices.current == nil,
              "the session's next event settles its approval and leaves the list")
        try? await Task.sleep(for: .milliseconds(600))
        check(controller.shapeSize.height == agentsHeight() && controller.shapeSize.height != listedHeight,
              "the page follows its contents as agents come and go")
        controller.toggle()
        await checkAgents(controller, check: check)
        await checkApprovals(controller, check: check)
        controller.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        outsideWindow.orderOut(nil)
        panel.orderOut(nil)
        if failures > 0 { exit(1) }
    }

    /// Steps from the hooks, over the same socket the hook process uses.
    @MainActor
    private static func checkAgents(_ controller: NotchController, check: (Bool, String) -> Void) async {
        func send(_ event: String) {
            let input = Data(event.utf8)
            Thread { AgentReport(source: .claude, input: input)?.send() }.start()
        }
        func waitUntil(_ done: () -> Bool) async {
            for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(25)) }
        }
        var agent: AgentSession? { controller.agentSessions["claude:agents"] }
        send(#"{"hook_event_name":"PreToolUse","session_id":"agents","tool_name":"Read","tool_input":{"file_path":"/a/b.swift"}}"#)
        try? await Task.sleep(for: .milliseconds(300))
        check(agent == nil, "a late step does not bring back a session that ended")
        NotchNotice.postEvent(from: .claude, input: Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"agents"}"#.utf8))
        await waitUntil { agent != nil }
        send(#"{"hook_event_name":"SubagentStart","session_id":"agents","agent_id":"h1","agent_type":"Explore"}"#)
        await waitUntil { agent?.helpers.isEmpty == false }
        send(#"{"hook_event_name":"PreToolUse","session_id":"agents","tool_name":"Read","tool_input":{"file_path":"/a/b.swift"}}"#)
        await waitUntil { agent?.activity != nil }
        check(agent?.helpers.first?.name == "Explore" && agent?.activity?.object == "b.swift",
              "the hook's steps reach the agent's row")
        controller.showsAgentActivity = false
        check(agent?.activity == nil && agent?.helpers.count == 1, "with details off the page shows only who is at work")
        controller.showsAgentActivity = true
        NotchNotice.postEvent(from: .claude, input: Data(
            #"{"hook_event_name":"Stop","session_id":"agents","background_tasks":[{"id":"h1","type":"subagent"}]}"#.utf8))
        await waitUntil { agent?.isAwaitingHelpers == true }
        check(agent?.isAwaitingHelpers == true && !controller.activeAgentSessions.isEmpty,
              "an agent whose subagent still works stays on the page")
        send(#"{"hook_event_name":"SubagentStop","session_id":"agents","agent_id":"h1"}"#)
        await waitUntil { agent?.isAwaitingHelpers == false }
        NotchNotice.postEvent(from: .claude, input: Data(#"{"hook_event_name":"Stop","session_id":"agents","background_tasks":[]}"#.utf8))
        await waitUntil { agent == nil }
        check(controller.restingAgents.last?.id == "claude:agents", "an agent that finished rests at the camp")
        NotchNotice.postEvent(from: .claude, input: Data(#"{"hook_event_name":"PermissionRequest","session_id":"agents"}"#.utf8))
        await waitUntil { agent?.state == .askedForApproval }
        send(#"{"hook_event_name":"PostToolBatch","session_id":"agents","tool_calls":[]}"#)
        await waitUntil { agent?.state == .working }
        check(agent?.state == .working && controller.notices.current?.kind != .approval,
              "a request answered in the terminal lowers the hand and settles its notice")
        NotchNotice.postEvent(from: .claude, input: Data(#"{"hook_event_name":"Interrupt","session_id":"agents"}"#.utf8))
        await waitUntil { agent == nil }
        check(agent == nil && !controller.restingAgents.contains { $0.id == "claude:agents" }, "the agent leaves when its turn is done or interrupted")
        controller.dismissNotice()
    }

    /// Answering from the notch, through the same socket and hook code the agents run.
    @MainActor
    private static func checkApprovals(_ controller: NotchController, check: (Bool, String) -> Void) async {
        final class Box: @unchecked Sendable { var output: Data? }
        func ask(_ source: NotchNotice.Source, session: String, agent: String? = nil, wait: TimeInterval = 10) -> Box {
            let box = Box()
            var event: [String: Any] = ["hook_event_name": "PermissionRequest", "session_id": session, "turn_id": "t1",
                                        "cwd": "/tmp/card-project", "tool_name": "Bash",
                                        "tool_input": ["command": "rm -rf build"]]
            event["agent_id"] = agent
            let input = try! JSONSerialization.data(withJSONObject: event)
            let parent = getppid()
            Thread {
                box.output = AgentApproval.runHook(source: source, input: input, parent: parent, wait: wait) { _ in }
            }.start()
            return box
        }
        func waitUntil(_ done: () -> Bool) async {
            for _ in 0..<400 where !done() { try? await Task.sleep(for: .milliseconds(25)) }
        }
        if controller.isExpanded { controller.toggle() }
        controller.dismissNotice()
        controller.codexNoticesEnabled = true
        controller.claudeNoticesEnabled = true
        let automatic = controller.automaticNoticeBanner
        controller.automaticNoticeBanner = false
        let hookWaits = controller.approvalHookWaits
        defer { controller.approvalHookWaits = hookWaits }

        // Settings that leave the hook in the background: the agent asks at once, no card.
        controller.approvalHookWaits = { _ in false }
        var started = Date()
        var hook = ask(.codex, session: "background")
        await waitUntil { hook.output != nil }
        check(hook.output == AgentApproval.output(.pass) && Date().timeIntervalSince(started) < 2 &&
              controller.pendingApprovals.isEmpty, "a hook the agent does not wait for gets no card")
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Interrupt","session_id":"background"}"#.utf8))
        await waitUntil { controller.notices.current == nil }
        controller.approvalHookWaits = { _ in true }

        hook = ask(.codex, session: "card")
        await waitUntil { controller.visiblePendingApproval != nil }
        let pending = controller.visiblePendingApproval
        check(pending?.request.summary == "rm -rf build" && pending?.handsOver == true &&
              controller.notices.visible?.project == "card-project",
              "a request waits on the notch with what it will run")
        check(controller.noticeBannerSpace == controller.approvalCardHeight + NotchController.noticeBannerGap,
              "the card shows even when banners do not open on their own")
        if let notice = controller.notices.visible { controller.answerApprovalFromCard(notice, allow: true) }
        try? await Task.sleep(for: .milliseconds(100))
        check(hook.output == nil && controller.visiblePendingApproval != nil,
              "a click the moment the card drops in does not answer it")
        try? await Task.sleep(for: .seconds(NotchController.approvalClickDelay))
        if let notice = controller.notices.visible { controller.answerApprovalFromCard(notice, allow: true) }
        await waitUntil { hook.output != nil }
        check(hook.output == AgentApproval.output(.allow) && controller.notices.current == nil &&
              controller.pendingApprovals.isEmpty && controller.noticeBannerSpace == 0 &&
              controller.agentSessions["codex:card"]?.state == .working,
              "Allow answers the agent and puts the card away")

        hook = ask(.claude, session: "deny")
        await waitUntil { controller.visiblePendingApproval != nil }
        check(controller.visiblePendingApproval?.handsOver == false, "Claude Code asks in its terminal at the same time")
        if let notice = controller.notices.visible { controller.answerApproval(notice, allow: false) }
        await waitUntil { hook.output != nil }
        check(hook.output == AgentApproval.output(.deny), "Deny answers the agent")

        // Two subagents of one session: the second takes the card, and answering it leaves the first waiting.
        let one = ask(.claude, session: "pair", agent: "h1")
        await waitUntil { controller.visiblePendingApproval?.asker == "h1" }
        let two = ask(.claude, session: "pair", agent: "h2")
        await waitUntil { controller.visiblePendingApproval?.asker == "h2" && one.output != nil }
        controller.answerApproval(session: "claude:pair", allow: true)
        await waitUntil { two.output != nil }
        check(one.output == AgentApproval.output(.pass) && two.output == AgentApproval.output(.allow) &&
              controller.agentSessions["claude:pair"]?.state == .askedForApproval && controller.notices.current != nil,
              "answering one subagent keeps the hand up for the other")
        controller.receiveReport(AgentReport(session: "claude:pair", step: .resolved(helper: "h1", call: nil)))
        check(controller.agentSessions["claude:pair"]?.state == .working && controller.notices.current == nil,
              "the hand goes down once the other is answered too")
        let stale = ask(.claude, session: "pair", agent: "h2")
        await waitUntil { controller.visiblePendingApproval != nil }
        controller.receiveReport(AgentReport(session: "claude:pair", step: .resolved(helper: "h2", call: nil)))
        await waitUntil { stale.output != nil }
        check(stale.output == AgentApproval.output(.pass) && controller.pendingApprovals.isEmpty,
              "a card leaves when its request was answered in the terminal")

        // Two sessions at once: the newer request shows, the other waits its turn.
        let first = ask(.claude, session: "first")
        await waitUntil { controller.visiblePendingApproval != nil }
        let second = ask(.claude, session: "second")
        await waitUntil { controller.pendingApprovals.count == 2 }
        check(controller.notices.visible?.sessionID == "claude:second" && controller.visiblePendingApproval != nil &&
              controller.notices.waiting.contains { $0.sessionID == "claude:first" },
              "a second request shows while the first waits its turn")
        controller.open(.agents)
        controller.reviewApproval(session: "claude:first")
        check(controller.notices.visible?.sessionID == "claude:first" && controller.noticeBannerSpace > controller.approvalCardHeight &&
              controller.pendingApprovals.count == 2, "a row opens its own request below the page and keeps the other waiting")
        controller.answerApproval(session: "claude:second", allow: true)
        await waitUntil { second.output != nil }
        check(second.output == AgentApproval.output(.allow) && first.output == nil &&
              controller.notices.visible?.sessionID == "claude:first" && controller.visiblePendingApproval != nil,
              "answering one in its row leaves the other's card open")
        controller.toggle()
        controller.dismissNotice()
        await waitUntil { first.output != nil }
        check(first.output == AgentApproval.output(.pass) && controller.pendingApprovals.isEmpty,
              "closing a card hands its request back to the agent")

        // Out of time: the agent asks in its own window and the notice stays until the session moves on.
        hook = ask(.codex, session: "late", wait: 1)
        await waitUntil { hook.output != nil }
        await waitUntil { controller.pendingApprovals.isEmpty }
        check(hook.output == AgentApproval.output(.pass) && controller.pendingApprovals.isEmpty &&
              controller.notices.current?.id == "late:t1", "a request nobody answered goes back to the agent")
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Interrupt","session_id":"late"}"#.utf8))
        await waitUntil { controller.notices.current == nil }

        controller.approvesInNotch = false
        started = Date()
        hook = ask(.codex, session: "off")
        await waitUntil { hook.output != nil }
        check(hook.output == AgentApproval.output(.pass) && Date().timeIntervalSince(started) < 2 &&
              controller.notices.current?.id == "off:t1" && controller.pendingApprovals.isEmpty,
              "with the switch off the agent asks at once, and the notice still arrives")
        controller.approvesInNotch = true
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Interrupt","session_id":"off"}"#.utf8))
        await waitUntil { controller.notices.current == nil }
        controller.automaticNoticeBanner = automatic
    }

    /// The banner below the collapsed bar once time is up. Its half-minute timeout is left out.
    @MainActor
    private static func checkTimerBanner(_ controller: NotchController, check: (Bool, String) -> Void) async {
        if controller.isExpanded { controller.toggle() }
        let countdown = controller.countdown
        func finish() async {
            countdown.start(at: .now - countdown.timer.duration)
            for _ in 0..<200 where !controller.timerBannerIsDue { try? await Task.sleep(for: .milliseconds(10)) }
        }
        countdown.setMode(.timer)
        countdown.setDuration(60)
        await finish()
        check(controller.showsTimerBanner && controller.noticeBannerSpace > 0, "a finished countdown shows its banner")
        controller.dismissTimerBanner()
        check(!countdown.timer.isActive && !controller.timerBannerIsDue && controller.noticeBannerSpace == 0,
              "dismissing the banner clears a plain timer and releases the space")

        await finish()
        countdown.start()
        check(countdown.timer.isRunning && !controller.timerBannerIsDue && controller.noticeBannerSpace == 0,
              "starting again puts the banner away")
        countdown.reset()

        countdown.setMode(.focus)
        await finish()
        controller.dismissTimerBanner()
        check(countdown.timer.state == .finished && !controller.timerBannerIsDue,
              "a finished focus keeps its bell, to offer the break")
        countdown.advance()
        check(countdown.timer.isRunning && countdown.timer.focus?.isBreak == true, "the break follows")
        countdown.setMode(.timer)

        let start = Date.now + 210
        controller.calendarModel.showSample(CalendarAgenda())
        controller.meetingReminderEnabled = true
        controller.calendarModel.showSample(CalendarAgenda(events: [
            CalendarEvent(id: "timer-meeting", title: "timer-meeting", start: start, end: start + 1800)
        ]))
        await finish()
        check(controller.meetingBanner != nil && !controller.showsTimerBanner, "a meeting's banner goes first")
        controller.dismissMeetingBanner()
        check(controller.showsTimerBanner && controller.noticeBannerSpace > 0, "the timer's banner follows it")
        controller.calendarModel.showSample(CalendarAgenda())
        controller.meetingReminderEnabled = false
        controller.dismissTimerBanner()
    }

    /// The banner below the collapsed bar before a meeting, with sample events so EventKit is
    /// never read. The half-minute timeout is left out to keep the check quick.
    @MainActor
    private static func checkMeetingBanner(_ controller: NotchController, check: (Bool, String) -> Void) async {
        if controller.isExpanded { controller.toggle() }
        func meeting(_ id: String, in seconds: TimeInterval) -> CalendarAgenda {
            let start = Date.now + seconds
            return CalendarAgenda(events: [CalendarEvent(id: id, title: id, start: start, end: start + 1800)])
        }
        // Samples first, so switching the reminder on never reads the real calendar.
        controller.calendarModel.showSample(CalendarAgenda())
        controller.meetingReminderEnabled = true
        controller.meetingReminderLead = 5
        controller.calendarModel.showSample(meeting("banner-standup", in: 210))
        check(controller.meetingBanner?.id == "banner-standup" && controller.showsCompactMeeting &&
              controller.noticeBannerSpace > 0,
              "a meeting within the lead shows its banner below the bar beside the badge")
        controller.testNotice()
        check(controller.meetingBanner?.id == "banner-standup" && controller.noticeBannerSpace > 0,
              "an agent's notice does not push the meeting banner aside")
        controller.dismissNotice()
        controller.dismissMeetingBanner()
        check(controller.meetingBanner == nil && controller.noticeBannerSpace == 0 && controller.showsCompactMeeting,
              "dismissing the banner releases its space and keeps the badge")
        controller.updateMeetingReminder()
        check(controller.meetingBanner == nil, "a meeting is announced once")

        controller.meetingReminderLead = 1
        controller.calendarModel.showSample(meeting("banner-review", in: 210))
        check(controller.meetingBanner == nil && !controller.showsCompactMeeting,
              "a meeting beyond a shorter lead is not reminded of yet")
        controller.meetingReminderLead = 5
        check(controller.meetingBanner?.id == "banner-review" && controller.showsCompactMeeting,
              "a longer lead reminds of it straight away")
        controller.calendarModel.showSample(CalendarAgenda())
        check(controller.meetingBanner == nil && !controller.showsCompactMeeting && controller.noticeBannerSpace == 0,
              "a meeting moved away takes its banner and badge with it")

        controller.calendarModel.showSample(meeting("banner-sync", in: 210))
        controller.showCalendar()
        check(controller.isExpanded && controller.selectedTab == .calendar && controller.meetingBanner == nil,
              "clicking the badge opens the Calendar page and puts the banner away")
        controller.toggle()

        // A nearly spent quota is announced when it resets; one with room to spare is not.
        // Whole seconds, as Claude Code reports them; a fraction can come back from the file a hair later.
        let resetsAt = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 + 3600).rounded())
        let usageFile = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: usageFile) }
        try? ClaudeUsage.save(ClaudeUsage.Snapshot(updatedAt: .now, windows: [
            AIUsageWindow(usedPercent: 94, windowDurationMins: 300, resetsAt: resetsAt.timeIntervalSince1970),
            AIUsageWindow(usedPercent: 40, windowDurationMins: 10_080, resetsAt: resetsAt.timeIntervalSince1970 + 86_400)
        ]), at: usageFile)
        let savedUsageFile = controller.claudeUsageFile
        controller.claudeUsageFile = usageFile
        controller.reloadClaudeUsage()
        // This Mac's own Codex limits may be armed too.
        func armedClaudeResets() -> Int { controller.armedQuotaResets.values.filter { $0.source == .claude }.count }
        check(armedClaudeResets() == 1,
              "only the nearly spent window waits for its reset")
        controller.dismissNotice()
        controller.announceQuotaResets(now: resetsAt.addingTimeInterval(-1))
        check(controller.notices.current == nil, "nothing is announced before the reset")
        controller.announceQuotaResets(now: resetsAt)
        check(controller.notices.current?.kind == .quotaReset && controller.notices.current?.project == "5 小時",
              "the reset of a nearly spent quota is announced")
        controller.dismissNotice()
        controller.reloadClaudeUsage()
        check(armedClaudeResets() == 0, "an announced reset is not armed again")
        controller.claudeUsageFile = savedUsageFile
        controller.reloadClaudeUsage()

        // During a meeting with a link, an agent's notice keeps quiet: badge only, no banner.
        let call = MeetingLink(url: URL(string: "https://meet.google.com/abc-defg-hij")!, provider: "Google Meet")
        controller.calendarModel.showSample(CalendarAgenda(events: [
            CalendarEvent(id: "quiet-call", title: "quiet-call", start: .now - 600, end: .now + 1200, meeting: call)
        ]))
        controller.dismissMeetingBanner()
        let automatic = controller.automaticNoticeBanner
        controller.automaticNoticeBanner = true
        check(controller.isInMeeting(), "a meeting with a link in progress counts as a meeting")
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Stop","session_id":"quiet","turn_id":"q1"}"#.utf8))
        for _ in 0..<200 where controller.notices.current?.id != "quiet:q1" {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.current?.isQuiet == true && controller.noticeBannerSpace == 0,
              "a notice during a meeting shows no banner of its own")
        controller.dismissNotice()
        controller.quietInMeetings = false
        NotchNotice.postEvent(from: .codex, input: Data(#"{"hook_event_name":"Stop","session_id":"quiet","turn_id":"q2"}"#.utf8))
        for _ in 0..<200 where controller.notices.current?.id != "quiet:q2" {
            try? await Task.sleep(for: .milliseconds(25))
        }
        check(controller.notices.current?.isQuiet == false && controller.noticeBannerSpace > 0,
              "with the setting off, a notice during a meeting opens its banner")
        controller.dismissNotice()
        controller.quietInMeetings = true
        controller.automaticNoticeBanner = automatic
        controller.calendarModel.showSample(CalendarAgenda())
        check(!controller.isInMeeting(), "no event in progress, no meeting")
        controller.calendarModel.showSample(CalendarAgenda())
        controller.meetingReminderEnabled = false
    }

    @MainActor
    private static func snowPixels(width: CGFloat, height: CGFloat) -> [Bool] {
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18)
        let renderer = ImageRenderer(content:
            NotchBackground(theme: .snow, outline: outline)
                .frame(width: width, height: height))
        guard let image = renderer.cgImage else { return [] }
        let bitmap = NSBitmapImageRep(cgImage: image)
        let center = bitmap.pixelsWide / 2
        return (0..<24).flatMap { y in
            (center - 100..<center + 100).map { x in
                (bitmap.colorAt(x: x, y: y)?.redComponent ?? 0) > 0.35
            }
        }
    }

    /// Whether this process holds an assertion that keeps the display awake, as the system reports it.
    static func holdsDisplayAssertion() -> Bool {
        var byProcess: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&byProcess) == kIOReturnSuccess,
              let all = byProcess?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        return (all[NSNumber(value: getpid())] ?? []).contains {
            $0[kIOPMAssertionTypeKey] as? String == kIOPMAssertPreventUserIdleDisplaySleep
        }
    }

    @MainActor
    static func checkKeepAwake(_ controller: NotchController, item: () -> NSMenuItem?, choose: (NSMenuItem?) -> Void,
                               check: (Bool, String) -> Void) async {
        let space = controller.compactDiscSpace
        let choices = item()?.submenu?.items.map(\.title)
        check(choices == ["30 分鐘", "1 小時", "2 小時", "一直開"] && item()?.state == .off && !holdsDisplayAssertion(),
              "keep awake offers its lengths and starts off")
        choose(item()?.submenu?.items.first { $0.title == "1 小時" })
        check(holdsDisplayAssertion() && controller.compactDiscSpace > space && item()?.state == .on
              && item()?.submenu?.items.first.map { $0.title.hasPrefix("保持喚醒到") && !$0.title.contains(" ") } == true,
              "an hour keeps the display awake and shows a cup beside the bar")
        controller.keepAwake.turnOn(for: nil)
        check(holdsDisplayAssertion() && controller.keepAwake.status(language: controller.settingsLanguage) == "保持喚醒中",
              "until turned off replaces the end and keeps the assertion")
        controller.compactKeepAwakeEnabled = false
        check(controller.compactDiscSpace == space && holdsDisplayAssertion(),
              "hiding the cup gives the bar its space back and keeps the Mac awake")
        controller.compactKeepAwakeEnabled = true
        check(controller.compactDiscSpace > space, "showing the cup again brings it back while still on")
        controller.keepAwake.turnOn(for: 0.2)
        for _ in 0..<40 where controller.keepAwake.isOn { try? await Task.sleep(for: .milliseconds(25)) }
        check(!controller.keepAwake.isOn && !holdsDisplayAssertion() && controller.compactDiscSpace == space,
              "the end releases the assertion and gives the bar its space back")
        controller.keepAwake.turnOn(for: nil)
        choose(item()?.submenu?.items.first { $0.title == "關閉" })
        check(!controller.keepAwake.isOn && !holdsDisplayAssertion(), "turning off from the menu releases the assertion")
    }
}

private extension NotchController {
    /// The record or the track's text shows beside the collapsed bar.
    var showsCompactPlayback: Bool { showsCompactDisc || (showsCompactText && !showsStatusSummary) }

    /// A finished reply or quota reset shows as the badge, not as an open banner.
    var showsCompletionNotice: Bool {
        notices.visible.map { $0.kind != .approval } == true && !notices.isReviewing
    }
}
