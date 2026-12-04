import AppKit
import SwiftUI

enum NotchTrigger: String, CaseIterable {
    case click
    case hover

    var title: String {
        switch self {
        case .click: "點擊"
        case .hover: "滑鼠停留"
        }
    }
}

enum NotchMotion: String {
    case standard
    case smooth
    case off

    func duration(expanding: Bool) -> TimeInterval {
        switch self {
        case .standard: expanding ? 0.25 : 0.19
        case .smooth: expanding ? 0.29 : 0.24
        case .off: 0
        }
    }
}

struct DisplayOption: Identifiable {
    let id: String
    let name: String
}

enum LyricTransition: String, CaseIterable {
    case rise, fade, off

    var title: String {
        switch self {
        case .rise: "上滑"
        case .fade: "淡入淡出"
        case .off: "關閉"
        }
    }
}

enum PlaybackTheme: String, CaseIterable {
    case mint, blue, rose, amber, graphite

    var title: String {
        switch self {
        case .mint: "薄荷綠"
        case .blue: "霧藍"
        case .rose: "玫瑰"
        case .amber: "琥珀"
        case .graphite: "石墨灰"
        }
    }

    var accent: Color {
        switch self {
        case .mint: Color(red: 0.65, green: 0.88, blue: 0.78)
        case .blue: Color(red: 0.62, green: 0.78, blue: 0.99)
        case .rose: Color(red: 0.99, green: 0.67, blue: 0.75)
        case .amber: Color(red: 0.98, green: 0.79, blue: 0.51)
        case .graphite: Color(red: 0.79, green: 0.81, blue: 0.84)
        }
    }

    var panelFill: LinearGradient {
        LinearGradient(colors: [.clear, accent.opacity(0.10)],
                       startPoint: .top, endPoint: .bottom)
    }
}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case general, notch, music

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "一般"
        case .notch: "瀏海"
        case .music: "音樂"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .notch: "rectangle.topthird.inset.filled"
        case .music: "music.note"
        }
    }
}


@MainActor
final class NotchController: NSObject, NSApplicationDelegate, ObservableObject {
    static let widthRange = -20.0...220.0
    static let thicknessRange = 12.0...72.0
    static let hoverDelayRange = 0.1...0.8
    static let compactLyricsHeight: CGFloat = 34
    private static let lyricsPreferenceKey = "notch.systemLyricsEnabled"

    @Published private(set) var isExpanded = false
    @Published private(set) var isResizingForToggle = false
    @Published private(set) var shapeSize = CGSize(width: 148, height: 28)
    @Published private(set) var cameraInset: CGFloat = 0
    @Published private(set) var collapsedWidth: CGFloat = 148
    @Published private(set) var displayOptions: [DisplayOption] = []
    @Published var settingsCategory: SettingsCategory? = .general
    @Published private(set) var showsCompactPlayback = false
    @Published var lyricsEnabled: Bool {
        didSet {
            guard lyricsEnabled != oldValue else { return }
            defaults.set(lyricsEnabled, forKey: Self.lyricsPreferenceKey)
            lyricsMenuItem?.state = lyricsEnabled ? .on : .off
            updatePlaybackObservation()
        }
    }
    @Published var preferredDisplayID: String? {
        didSet {
            guard preferredDisplayID != oldValue else { return }
            defaults.set(preferredDisplayID, forKey: "notch.preferredDisplayID")
            displayID = nil
            updatePanelSize()
        }
    }
    @Published var widthAdjustment: Double {
        didSet {
            defaults.set(widthAdjustment, forKey: "notch.widthAdjustment")
            updatePanelSize()
        }
    }
    @Published var thickness: Double {
        didSet {
            defaults.set(thickness, forKey: "notch.thickness")
            updatePanelSize()
        }
    }
    @Published var trigger: NotchTrigger {
        didSet {
            defaults.set(trigger.rawValue, forKey: "notch.trigger")
            hoverTask?.cancel()
        }
    }
    @Published var motion: NotchMotion {
        didSet { defaults.set(motion.rawValue, forKey: "notch.motion") }
    }
    @Published var lyricTransition: LyricTransition {
        didSet { defaults.set(lyricTransition.rawValue, forKey: "notch.lyricTransition") }
    }
    @Published var playbackTheme: PlaybackTheme {
        didSet { defaults.set(playbackTheme.rawValue, forKey: "notch.playbackTheme") }
    }
    @Published var hoverDelay: Double {
        didSet {
            defaults.set(hoverDelay, forKey: "notch.hoverDelay")
            hoverTask?.cancel()
        }
    }

    let lyrics = LyricsPlayback()
    private let defaults: UserDefaults
    private var panel: NotchPanel?
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var lyricsMenuItem: NSMenuItem?
    private var displayID: NSNumber?
    private var hoverTask: Task<Void, Never>?
    private var toggleTransition: Task<Void, Never>?
    private var dismissalMonitors: [Any] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let oldLyricsKeys = ["notch.browserLyricsEnabled", "notch.lyricsEnabled"]
        let previousLyricsPreference = oldLyricsKeys.lazy.compactMap { defaults.object(forKey: $0) as? Bool }.first
        lyricsEnabled = (defaults.object(forKey: Self.lyricsPreferenceKey) as? Bool) ?? previousLyricsPreference ?? false
        preferredDisplayID = defaults.string(forKey: "notch.preferredDisplayID")
        let previousWidth: Double? = switch defaults.string(forKey: "notch.width") {
        case "窄": -20
        case "寬": 44
        default: nil
        }
        let savedWidth = defaults.object(forKey: "notch.widthAdjustment") as? Double ?? previousWidth ?? 0
        widthAdjustment = min(Self.widthRange.upperBound, max(Self.widthRange.lowerBound, savedWidth))
        let savedThickness = defaults.object(forKey: "notch.thickness") as? Double ?? 28
        thickness = min(Self.thicknessRange.upperBound, max(Self.thicknessRange.lowerBound, savedThickness))
        let savedDelay = defaults.object(forKey: "notch.hoverDelay") as? Double ?? 0.4
        hoverDelay = min(Self.hoverDelayRange.upperBound, max(Self.hoverDelayRange.lowerBound, savedDelay))
        let savedTrigger = defaults.string(forKey: "notch.trigger") ?? ""
        let legacyTrigger: [String: NotchTrigger] = ["點擊": .click, "滑鼠停留": .hover]
        trigger = NotchTrigger(rawValue: savedTrigger) ?? legacyTrigger[savedTrigger] ?? .click
        let savedMotion = defaults.string(forKey: "notch.motion") ?? ""
        let legacyMotion: [String: NotchMotion] = ["標準": .standard, "平穩": .smooth, "關閉": .off]
        motion = NotchMotion(rawValue: savedMotion) ?? legacyMotion[savedMotion] ?? .standard
        lyricTransition = LyricTransition(rawValue: defaults.string(forKey: "notch.lyricTransition") ?? "") ?? .rise
        playbackTheme = PlaybackTheme(rawValue: defaults.string(forKey: "notch.playbackTheme") ?? "") ?? .mint
        super.init()

        if previousLyricsPreference != nil {
            defaults.set(lyricsEnabled, forKey: Self.lyricsPreferenceKey)
            oldLyricsKeys.forEach { defaults.removeObject(forKey: $0) }
        }
        if defaults.object(forKey: "notch.width") != nil {
            defaults.set(widthAdjustment, forKey: "notch.widthAdjustment")
            defaults.removeObject(forKey: "notch.width")
        }
        if legacyTrigger[savedTrigger] != nil {
            defaults.set(trigger.rawValue, forKey: "notch.trigger")
        }
        if legacyMotion[savedMotion] != nil {
            defaults.set(motion.rawValue, forKey: "notch.motion")
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = NotchPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let hostingView = NotchHostingView(rootView: NotchView(controller: self))
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        panel.contentView = hostingView
        self.panel = panel
        lyrics.didChange = { [weak self] in
            guard let self else { return }
            let hasPlayback = self.lyrics.lyrics != nil
            if self.showsCompactPlayback != hasPlayback {
                self.showsCompactPlayback = hasPlayback
                if !self.isExpanded && !self.isResizingForToggle { self.positionPanel() }
            }
            self.objectWillChange.send()
        }
        updateDisplayOptions()
        positionPanel()
        panel.orderFrontRegardless()
        installStatusItem()
        updatePlaybackObservation()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        updateDisplayOptions()
        positionPanel()
        panel?.orderFrontRegardless()
    }

    func applicationWillTerminate(_ notification: Notification) {
        toggleTransition?.cancel()
        hoverTask?.cancel()
        dismissalMonitors.forEach(NSEvent.removeMonitor)
        lyrics.stop()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "Boughmate")
        item.button?.toolTip = "Boughmate"

        let menu = NSMenu()
        let settings = NSMenuItem(title: "設定⋯", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let lyricsItem = NSMenuItem(title: "同步歌詞（LRCLIB）", action: #selector(toggleLyrics), keyEquivalent: "")
        lyricsItem.target = self
        lyricsItem.state = lyricsEnabled ? .on : .off
        menu.addItem(lyricsItem)
        lyricsMenuItem = lyricsItem
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "結束 Boughmate", action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleLyrics() {
        lyricsEnabled.toggle()
    }

    private func updatePlaybackObservation() {
        lyrics.setLyricsEnabled(lyricsEnabled)
        if lyricsEnabled || isExpanded {
            if lyrics.connection == .off { lyrics.start() }
        } else if lyrics.connection != .off {
            lyrics.stop()
        }
    }

    func reconnectPlayback() {
        guard lyricsEnabled || isExpanded else { return }
        lyrics.stop()
        lyrics.start()
    }

    func showMusicSettings() {
        settingsCategory = .music
        showSettings()
    }

    func toggle() {
        hoverTask?.cancel()
        setExpanded(!isExpanded)
    }

    private func updatePanelSize() {
        hoverTask?.cancel()
        positionPanel()
    }

    private func setExpanded(_ expanded: Bool) {
        toggleTransition?.cancel()
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0
            : motion.duration(expanding: expanded)
        isResizingForToggle = duration > 0
        isExpanded = expanded
        updatePlaybackObservation()
        if expanded {
            startMonitoringDismissal()
        } else {
            dismissalMonitors.forEach(NSEvent.removeMonitor)
            dismissalMonitors.removeAll()
        }
        positionPanel(duration: duration)
        guard duration > 0 else { return }
        toggleTransition = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            if !self.isExpanded { self.positionPanel() }
            withAnimation(.easeOut(duration: 0.12)) { self.isResizingForToggle = false }
        }
    }

    private func startMonitoringDismissal() {
        guard dismissalMonitors.isEmpty else { return }
        let mouseDown: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // AppKit delivers these monitor callbacks on the main thread.
        let local = NSEvent.addLocalMonitorForEvents(matching: [mouseDown, .keyDown]) { [weak self] event in
            guard let self, self.isExpanded else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }
                self.setExpanded(false)
                return nil
            }
            if let window = event.window, window === self.panel || window === self.settingsWindow {
                return event
            }
            self.setExpanded(false)
            return event
        }
        let outsideClick = NSEvent.addGlobalMonitorForEvents(matching: mouseDown) { [weak self] _ in
            guard let self, self.isExpanded else { return }
            self.setExpanded(false)
        }
        let globalEscape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, self.isExpanded else { return }
            self.setExpanded(false)
        }
        dismissalMonitors = [local, outsideClick, globalEscape].compactMap { $0 }
    }

    @objc func showSettings() {
        hoverTask?.cancel()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 500),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Boughmate 設定"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 540, height: 360)
            let content = NSHostingView(rootView: NotchSettingsView(controller: self))
            content.sizingOptions = []
            window.contentView = content
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func hoverChanged(_ isInside: Bool) {
        hoverTask?.cancel()
        hoverTask = nil
        guard isInside, trigger == .hover, !isExpanded else { return }
        let delay = hoverDelay
        hoverTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.hoverTask = nil
            self.setExpanded(true)
        }
    }

    private static let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")

    private func persistentID(for screen: NSScreen) -> String? {
        guard let id = screen.deviceDescription[Self.screenNumber] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(id.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func updateDisplayOptions() {
        let screens = NSScreen.screens
        let nameCounts = Dictionary(grouping: screens, by: \.localizedName)
        displayOptions = screens.enumerated().compactMap { index, screen in
            guard let id = persistentID(for: screen) else { return nil }
            let name = screen.localizedName
            let title = nameCounts[name, default: []].count > 1 ? "\(name)（螢幕 \(index + 1)）" : name
            return DisplayOption(id: id, name: title)
        }
    }

    private func positionPanel(duration: TimeInterval = 0) {
        let screens = NSScreen.screens
        let preferredScreen = preferredDisplayID.flatMap { id in
            screens.first { persistentID(for: $0) == id }
        }
        let currentScreen = screens.first { screen in
            guard let displayID else { return false }
            return screen.deviceDescription[Self.screenNumber] as? NSNumber == displayID
        }
        let pointerScreen = screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        guard let panel, let screen = preferredScreen ?? currentScreen ?? pointerScreen ?? screens.first else { return }
        displayID = screen.deviceDescription[Self.screenNumber] as? NSNumber
        let topInset = screen.safeAreaInsets.top
        cameraInset = topInset
        var centerX = screen.frame.midX
        var automaticWidth: CGFloat = 148
        var minimumWidth: CGFloat = 0
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX {
            centerX = (left.maxX + right.minX) / 2
            minimumWidth = right.minX - left.maxX
            automaticWidth = minimumWidth + 20
        }
        let availableWidth = 2 * min(centerX - screen.frame.minX, screen.frame.maxX - centerX)
        collapsedWidth = min(availableWidth, max(minimumWidth, automaticWidth + widthAdjustment))
        let expandedWidth = min(availableWidth, max(320, collapsedWidth + 72))
        let expandedHeight = topInset + max(202, thickness + 40)
        let compactHeight = topInset + (showsCompactPlayback ? max(thickness, Self.compactLyricsHeight) : thickness)
        let target = CGSize(width: isExpanded ? expandedWidth : collapsedWidth,
                            height: isExpanded ? expandedHeight : compactHeight)
        let top = screen.frame.maxY
        let targetFrame = NSRect(x: centerX - target.width / 2, y: top - target.height,
                                 width: target.width, height: target.height)
        shapeSize = target
        // Use the same animator for immediate updates so they supersede any in-flight resize.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(targetFrame, display: true)
        }
    }
}

final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
