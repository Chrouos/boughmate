import AppKit
import SwiftUI

@main
enum Boughmate {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let controller = NotchController()
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

private enum NotchTrigger: String, CaseIterable {
    case click = "點擊"
    case hover = "滑鼠停留"
}

private enum NotchMotion: String, CaseIterable {
    case standard = "標準"
    case smooth = "平穩"
    case off = "關閉"

    func duration(expanding: Bool) -> TimeInterval {
        switch self {
        case .standard: expanding ? 0.25 : 0.19
        case .smooth: expanding ? 0.29 : 0.24
        case .off: 0
        }
    }
}

@MainActor
private final class NotchController: NSObject, NSApplicationDelegate, ObservableObject {
    static let widthRange = -20.0...220.0
    static let thicknessRange = 12.0...72.0
    static let hoverDelayRange = 0.1...0.8

    @Published private(set) var isExpanded = false
    @Published private(set) var shapeSize = CGSize(width: 148, height: 28)
    @Published private(set) var collapsedWidth: CGFloat = 148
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
    @Published var hoverDelay: Double {
        didSet {
            defaults.set(hoverDelay, forKey: "notch.hoverDelay")
            hoverTask?.cancel()
        }
    }

    private let defaults: UserDefaults
    private var panel: NotchPanel?
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var displayID: NSNumber?
    private var hoverTask: Task<Void, Never>?
    private var dismissalMonitors: [Any] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let previousWidth: Double = switch defaults.string(forKey: "notch.width") {
        case "窄": -20
        case "寬": 44
        default: 0
        }
        let savedWidth = defaults.object(forKey: "notch.widthAdjustment") as? Double ?? previousWidth
        widthAdjustment = min(Self.widthRange.upperBound, max(Self.widthRange.lowerBound, savedWidth))
        let savedThickness = defaults.object(forKey: "notch.thickness") as? Double ?? 28
        thickness = min(Self.thicknessRange.upperBound, max(Self.thicknessRange.lowerBound, savedThickness))
        let savedDelay = defaults.object(forKey: "notch.hoverDelay") as? Double ?? 0.4
        hoverDelay = min(Self.hoverDelayRange.upperBound, max(Self.hoverDelayRange.lowerBound, savedDelay))
        trigger = NotchTrigger(rawValue: defaults.string(forKey: "notch.trigger") ?? "") ?? .click
        motion = NotchMotion(rawValue: defaults.string(forKey: "notch.motion") ?? "") ?? .standard
        super.init()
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
        positionPanel()
        panel.orderFrontRegardless()
        installStatusItem()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        positionPanel()
        panel?.orderFrontRegardless()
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
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "結束 Boughmate", action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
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
        isExpanded = expanded
        if expanded {
            startMonitoringDismissal()
        } else {
            dismissalMonitors.forEach(NSEvent.removeMonitor)
            dismissalMonitors.removeAll()
        }
        positionPanel(animate: true)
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
                contentRect: NSRect(x: 0, y: 0, width: 560, height: 490),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Boughmate 設定"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 420, height: 320)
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

    private func positionPanel(animate: Bool = false) {
        let screens = NSScreen.screens
        let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")
        let currentScreen = screens.first { screen in
            guard let displayID else { return false }
            return screen.deviceDescription[screenNumber] as? NSNumber == displayID
        }
        let pointerScreen = screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        guard let panel, let screen = currentScreen ?? pointerScreen ?? screens.first else { return }
        displayID = screen.deviceDescription[screenNumber] as? NSNumber
        let topInset = screen.safeAreaInsets.top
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
        let expandedWidth = min(availableWidth, max(260, collapsedWidth + 72))
        let expandedHeight = topInset + max(112, thickness + 40)
        let target = CGSize(width: isExpanded ? expandedWidth : collapsedWidth,
                            height: isExpanded ? expandedHeight : topInset + thickness)
        let top = screen.frame.maxY
        let targetFrame = NSRect(x: centerX - target.width / 2, y: top - target.height,
                                 width: target.width, height: target.height)
        let duration = animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? motion.duration(expanding: isExpanded)
            : 0
        withAnimation(duration > 0 ? .easeOut(duration: duration) : nil) {
            shapeSize = target
        }
        // Use the same animator for immediate updates so they supersede any in-flight resize.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(targetFrame, display: true)
        }
    }
}

private final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct NotchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

private struct NotchView: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16)
        Button(action: controller.toggle) {
            outline.fill(.black)
                .contentShape(outline)
        }
        .buttonStyle(NotchButtonStyle())
        .accessibilityLabel(controller.isExpanded ? "收合 Boughmate" : "展開 Boughmate")
        .onHover(perform: controller.hoverChanged)
        .contextMenu {
            Button("設定⋯", action: controller.showSettings)
            Button("結束 Boughmate") { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct NotchSettingsView: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    preview

                    VStack(alignment: .leading, spacing: 12) {
                        Text("收合尺寸").font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                            GridRow {
                                Text("寬度")
                                Slider(value: $controller.widthAdjustment, in: NotchController.widthRange, step: 1)
                                    .accessibilityLabel("收合寬度")
                                    .accessibilityValue("\(Int(controller.collapsedWidth)) 點")
                                measurement("\(Int(controller.collapsedWidth)) 點")
                            }
                            GridRow {
                                Text("厚度")
                                Slider(value: $controller.thickness, in: NotchController.thicknessRange, step: 1)
                                    .accessibilityLabel("收合厚度")
                                measurement("\(Int(controller.thickness)) 點")
                            }
                        }
                    }

                    Divider()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("互動與動畫").font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                            GridRow {
                                Text("展開方式")
                                Picker("展開方式", selection: $controller.trigger) {
                                    ForEach(NotchTrigger.allCases, id: \.self) { option in
                                        Text(option.rawValue).tag(option)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                            }
                            if controller.trigger == .hover {
                                GridRow {
                                    Text("停留延遲")
                                    HStack {
                                        Slider(value: $controller.hoverDelay, in: NotchController.hoverDelayRange, step: 0.05)
                                            .accessibilityLabel("停留延遲")
                                        measurement("\(controller.hoverDelay.formatted(.number.precision(.fractionLength(2)))) 秒")
                                    }
                                }
                            }
                            GridRow {
                                Text("動畫風格")
                                Picker("動畫風格", selection: $controller.motion) {
                                    ForEach(NotchMotion.allCases, id: \.self) { option in
                                        Text(option.rawValue).tag(option)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                            }
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }

            Divider()
            HStack {
                Button("恢復預設尺寸") {
                    controller.widthAdjustment = 0
                    controller.thickness = 28
                }
                .disabled(controller.widthAdjustment == 0 && controller.thickness == 28)
                Spacer()
                Button(controller.isExpanded ? "試播收合" : "試播展開", action: controller.toggle)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(.bar)
        }
    }

    private var preview: some View {
        let border = RoundedRectangle(cornerRadius: 10)
        return VStack(spacing: 0) {
            UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                .fill(.black)
                .frame(width: controller.shapeSize.width * 0.5, height: controller.shapeSize.height * 0.5)
        }
        .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 100, alignment: .top)
        .background(.quaternary, in: border)
        .clipShape(border)
        .overlay { border.strokeBorder(.quaternary) }
        .accessibilityHidden(true)
    }

    private func measurement(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(minWidth: 56, alignment: .trailing)
    }
}
