import AppKit
import SwiftUI

/// Tucks the menu bar icons left of a line away, and shows them again for a while. An arrow beside the line
/// does both.
///
/// It decides when. `Bar` does it, so the checks and the previews never touch the real menu bar. Nothing
/// happens there before `start`.
@MainActor
final class MenuBarTuck: ObservableObject {
    /// Saved by its raw value, so it is the same after a relaunch.
    enum State: String {
        case off
        /// Turned on, and never used since. Nothing is hidden before the person asks for it.
        case arranging
        /// Shown for a while, and then tucked again.
        case shown
        case tucked

        enum Event {
            case turnOn, turnOff
            /// On the arrow or in Boughmate's menu. Without the line on the arrow's left, tucking would take the
            /// arrow away too.
            case click(isInOrder: Bool)
            case timeUp(isInOrder: Bool)
        }

        func after(_ event: Event) -> State {
            switch (self, event) {
            case (.off, .turnOn): .arranging
            case (_, .turnOff): .off
            case (.off, _), (_, .turnOn), (.arranging, .timeUp): self
            case (.tucked, .click): .shown
            case (_, .click(let isInOrder)), (_, .timeUp(let isInOrder)): isInOrder ? .tucked : .arranging
            }
        }
    }

    /// The menu bar, as far as this changes or asks it.
    struct Bar {
        /// Adds the arrow and the line. Without a spot they go where they were last.
        var add: (_ spot: CGFloat?) -> Void
        var remove: () -> Void
        /// Makes the line long or short, and points the arrow.
        var draw: (_ isTucked: Bool) -> Void
        /// The person dragged the two somewhere, or they were placed before.
        var hasPlace: () -> Bool
        /// Where the two can go so that they are seen, the best first.
        var spots: () -> [CGFloat]
        var frames: () -> (arrow: CGRect, line: CGRect)?
        /// Whether macOS found room for both, and nothing covers them.
        var isSeen: () -> Bool
        /// The pointer is in the menu bar, or a menu is open.
        var isBusy: () -> Bool
        /// Says why nothing was tucked.
        var explain: () -> Void
    }

    static var showTime: Duration = .seconds(10)
    /// How long to wait before looking again whether the person is done with the menu bar.
    static var busyPause: Duration = .seconds(2)
    /// macOS takes a moment to lay a new item out, and the collapsed bar another to give way to it.
    static var layoutTime: Duration = .seconds(2)
    private static let key = "menuBar.tuck"

    @Published private(set) var state: State
    /// The line stands right of the arrow, which kept the icons from being tucked away.
    @Published private(set) var isOutOfOrder = false
    /// Called when icons come or go.
    var onChange: () -> Void = {}

    private let defaults: UserDefaults
    private var bar: Bar?
    private var placing: Task<Void, Never>?
    private var tucking: Task<Void, Never>?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        state = defaults.string(forKey: Self.key).flatMap(State.init) ?? .off
    }

    func start(on bar: Bar) {
        self.bar = bar
        guard state != .off else { return }
        place()
        // Nobody can tell yet which of the two is on the left, so even tucked icons show for a moment.
        if state != .arranging { tuck(after: state == .tucked ? Self.layoutTime : Self.showTime) }
    }

    /// Puts everything back. What was chosen stays saved.
    func stop() {
        placing?.cancel()
        tucking?.cancel()
        if state != .off { bar?.remove() }
        bar = nil
    }

    func setOn(_ isOn: Bool) {
        guard isOn != (state != .off) else { return }
        move(isOn ? .turnOn : .turnOff)
        if isOn {
            place()
        } else {
            placing?.cancel()
            bar?.remove()
        }
    }

    func click() {
        guard state != .off else { return }
        move(.click(isInOrder: isInOrder))
        if isOutOfOrder { bar?.explain() }
    }

    /// Draws the two again, as in another language.
    func redraw() {
        if state != .off { bar?.draw(state == .tucked) }
    }

    private var isInOrder: Bool {
        guard let frames = bar?.frames() else { return false }
        return frames.line.midX < frames.arrow.midX
    }

    private func move(_ event: State.Event) {
        switch event {
        case .click(let isInOrder) where state != .tucked: isOutOfOrder = !isInOrder
        case .timeUp(let isInOrder): isOutOfOrder = !isInOrder
        default: isOutOfOrder = false
        }
        tucking?.cancel()
        state = state.after(event)
        defaults.set(state.rawValue, forKey: Self.key)
        redraw()
        if state == .shown { tuck(after: Self.showTime) }
        onChange()
    }

    private func tuck(after delay: Duration) {
        tucking?.cancel()
        tucking = Task { [weak self] in
            var pause = delay
            repeat {
                do { try await Task.sleep(for: pause) } catch { return }
                pause = Self.busyPause
            } while self?.bar.map { $0.isBusy() || $0.frames() == nil } == true
            guard !Task.isCancelled, let self else { return }
            self.move(.timeUp(isInOrder: self.isInOrder))
        }
    }

    /// The first time the two go left of the icons that are seen now. In a full menu bar they can end up behind
    /// the notch there, or under the collapsed bar, so they then move right, one icon at a time.
    private func place() {
        guard let bar else { return }
        placing?.cancel()
        let spots: [CGFloat?] = bar.hasPlace() ? [nil] : bar.spots()
        guard let first = spots.first else { return }
        bar.add(first)
        bar.draw(false)
        placing = Task { [weak self] in
            for spot in spots.dropFirst() {
                do { try await Task.sleep(for: Self.layoutTime) } catch { return }
                guard let self, self.state == .arranging, !bar.isSeen() else { return }
                bar.remove()
                bar.add(spot)
                bar.draw(false)
                self.onChange()
            }
        }
    }

    // MARK: Reading the menu bar

    /// macOS keeps an item's place as the distance from the right end of the menu bar to the item's right
    /// end, without the 8 points around it. These fall between two icons: left of each of the first few that
    /// are seen. With no icon to go by it is a place near the right end.
    nonisolated static func spots(icons: [CGRect], display: CGRect) -> [CGFloat] {
        let edges = icons.map(\.minX).sorted().prefix(4)
        return edges.isEmpty ? [250] : edges.map { display.maxX - $0 - 8 }
    }

    /// Menus have a level of their own. What an icon opens instead of a menu hangs below the menu bar, at the
    /// icons' level or higher. Boughmate's own panel does too, and does not count.
    nonisolated static func isMenuOpen(in windows: [FullScreenDetector.Window], displays: [CGRect], ownPID: pid_t) -> Bool {
        let menu = Int(CGWindowLevelForKey(.popUpMenuWindow)), icon = Int(CGWindowLevelForKey(.statusWindow))
        return windows.contains { window in
            window.layer == menu || ((icon..<menu).contains(window.layer) && window.ownerPID != ownPID && window.bounds.height > 50
                && displays.contains { $0.contains(CGPoint(x: window.bounds.midX, y: window.bounds.midY))
                    && (20...60).contains(window.bounds.minY - $0.minY) })
        }
    }
}

/// The arrow and the line in the menu bar. macOS lays the items out from the right, so a line longer than the
/// menu bar pushes everything left of it off the screen. Nothing of another app is changed: the icons are back
/// when the line is short again, and when Boughmate ends in any way.
@MainActor
final class MenuBarTuckItems: NSObject {
    /// `names` keep the places apart from those of another copy, such as a check. `cover` is the collapsed bar,
    /// which lies over the menu bar.
    static func bar(names: (arrow: String, line: String) = ("BoughmateTuckArrow", "BoughmateTuckLine"),
                    language: @escaping () -> SettingsLanguage, cover: @escaping () -> CGRect? = { nil },
                    click: @escaping () -> Void) -> MenuBarTuck.Bar {
        let items = MenuBarTuckItems(names: names, language: language, cover: cover, click: click)
        return MenuBarTuck.Bar(add: items.add, remove: items.remove, draw: items.draw, hasPlace: { items.hasPlace },
                               spots: items.spots, frames: { items.frames }, isSeen: { items.isSeen },
                               isBusy: items.isBusy, explain: items.explain)
    }

    private static let lineLength: CGFloat = 8
    private let names: (arrow: String, line: String)
    private let language: () -> SettingsLanguage
    private let cover: () -> CGRect?
    private let click: () -> Void
    private var arrow: NSStatusItem?
    private var line: NSStatusItem?
    private var explanation: NSPopover?

    private init(names: (arrow: String, line: String), language: @escaping () -> SettingsLanguage,
                 cover: @escaping () -> CGRect?, click: @escaping () -> Void) {
        self.names = names
        self.language = language
        self.cover = cover
        self.click = click
    }

    /// AppKit keeps the places in the app's own preferences, and moves them along when someone drags an item.
    private static func placeKey(_ name: String) -> String { "NSStatusItem Preferred Position " + name }

    private var hasPlace: Bool {
        [names.arrow, names.line].allSatisfy { UserDefaults.standard.object(forKey: Self.placeKey($0)) != nil }
    }

    private func add(at spot: CGFloat?) {
        if let spot {
            UserDefaults.standard.set(Double(spot) - 1, forKey: Self.placeKey(names.arrow))
            UserDefaults.standard.set(Double(spot), forKey: Self.placeKey(names.line))
        }
        let arrow = NSStatusBar.system.statusItem(withLength: 18), line = NSStatusBar.system.statusItem(withLength: Self.lineLength)
        arrow.autosaveName = names.arrow
        line.autosaveName = names.line
        arrow.button?.target = self
        arrow.button?.action = #selector(clicked)
        self.arrow = arrow
        self.line = line
    }

    private func remove() {
        explanation?.close()
        line?.length = Self.lineLength
        for item in [line, arrow].compactMap({ $0 }) {
            // AppKit forgets the place of an item that is removed.
            let key = Self.placeKey(item.autosaveName), place = UserDefaults.standard.object(forKey: key)
            NSStatusBar.system.removeStatusItem(item)
            UserDefaults.standard.set(place, forKey: key)
        }
        line = nil
        arrow = nil
    }

    private func draw(isTucked: Bool) {
        let language = language()
        let title = language.text(isTucked ? "顯示收起的圖示" : "收起選單列圖示")
        arrow?.button?.image = NSImage(systemSymbolName: isTucked ? "chevron.left" : "chevron.right", accessibilityDescription: nil)
        arrow?.button?.toolTip = title
        arrow?.button?.setAccessibilityLabel(title)
        let widest = NSScreen.screens.map(\.frame.width).max() ?? 0
        line?.length = isTucked ? max(4000, widest + 200) : Self.lineLength
        line?.button?.image = isTucked ? nil : Self.lineImage
        line?.button?.toolTip = language.text("按住 ⌘ 把圖示拖到這條線左邊，就能收起來")
        line?.button?.setAccessibilityLabel(language.text("收納圖示的分隔線"))
    }

    private static let lineImage: NSImage = {
        let image = NSImage(size: NSSize(width: 1, height: 14), flipped: false) { rect in
            NSColor.black.withAlphaComponent(0.6).setFill()
            rect.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    @objc private func clicked() { click() }

    private var frames: (arrow: CGRect, line: CGRect)? {
        guard let arrow = arrow?.button?.window?.frame, let line = line?.button?.window?.frame else { return nil }
        return (arrow, line)
    }

    /// An item without room keeps a frame, but its window is not among those on the screen.
    private var isSeen: Bool {
        guard let frames else { return false }
        let seen = MenuBarIcons.frames(in: FullScreenDetector.onScreenWindows()), cover = cover()
        return [frames.arrow, frames.line].allSatisfy { item in
            seen.contains { abs($0.midX - item.midX) <= 4 } && cover?.contains(CGPoint(x: item.midX, y: item.midY)) != true
        }
    }

    /// Every display has the same items. The one with a notch has the least room for them.
    private func spots() -> [CGFloat] {
        let icons = MenuBarIcons.frames(in: FullScreenDetector.onScreenWindows())
        let screens = NSScreen.screens.sorted { $0.safeAreaInsets.top > $1.safeAreaInsets.top }
        for screen in screens {
            let display = FullScreenDetector.bounds(of: screen), shown = icons.filter { MenuBarIcons.isInMenuBar($0, of: display) }
            if !shown.isEmpty { return MenuBarTuck.spots(icons: shown, display: display) }
        }
        return MenuBarTuck.spots(icons: [], display: .zero)
    }

    private func isBusy() -> Bool {
        let pointer = NSEvent.mouseLocation
        let isInMenuBar = NSScreen.screens.contains { screen in
            let height = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
            return NSMouseInRect(pointer, screen.frame, false) && pointer.y >= screen.frame.maxY - height
        }
        return isInMenuBar || MenuBarTuck.isMenuOpen(in: FullScreenDetector.onScreenWindows(),
                                                     displays: NSScreen.screens.map(FullScreenDetector.bounds),
                                                     ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    private func explain() {
        guard let button = arrow?.button else { return }
        explanation?.close()
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: Text(language().text(MenuBarTuck.outOfOrderText))
            .font(.callout).fixedSize(horizontal: false, vertical: true).frame(width: 220).padding(12))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        explanation = popover
        // A click in another app does not close it.
        Task { [weak popover] in
            try? await Task.sleep(for: .seconds(6))
            popover?.close()
        }
    }
}

extension MenuBarTuck {
    /// The arrow's own hint, and the same in Settings.
    static let outOfOrderText = "線在箭頭的右邊，收不起來。按住 ⌘ 把線拖到箭頭左邊。"
}
