import AppKit

/// Where the icons in the menu bar are, read now and then while the collapsed bar could cover them.
///
/// macOS tells no app when an icon comes, goes or changes its width. Their windows can be read without a
/// permission, but not which app each belongs to.
@MainActor
final class MenuBarIcons {
    /// An icon that keeps changing its width would make the bar breathe with it. The bar gives way at once,
    /// but takes room back only after it has been free for this long.
    nonisolated static let hold: TimeInterval = 12
    static var interval: Duration = .seconds(5)
    /// An icon shows up a moment after its app has started or the line has moved.
    static var settling: [Duration] = [.milliseconds(400), .milliseconds(1100)]

    /// The windows of the visible icons, in window-list coordinates. The checks hand over their own.
    var read: () -> [CGRect] = { frames(in: FullScreenDetector.onScreenWindows()) }
    /// Called after each look, except for the one that `setActive` takes at once.
    var onLook: () -> Void = {}

    private var readings: [(date: Date, icons: [CGRect])] = []
    private var watching: Task<Void, Never>?
    private var apps: NSKeyValueObservation?

    var isActive: Bool { watching != nil }

    /// Nothing is read while inactive. Turning it on reads once before it returns, so that the bar can be
    /// placed with what is there now.
    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        if active {
            look()
            watch()
            // Menu bar apps have no Dock icon, and macOS announces a launch only for those that do.
            apps = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
                Task { @MainActor in self?.lookSoon() }
            }
        } else {
            watching?.cancel()
            watching = nil
            apps = nil
        }
    }

    /// Something may have moved the icons.
    func lookSoon() {
        guard isActive else { return }
        watching?.cancel()
        watch()
    }

    /// The icons are somewhere else altogether, as after a display came or went.
    func startOver() {
        readings = []
        guard isActive else { return }
        look()
        lookSoon()
    }

    private func watch() {
        watching = Task { [weak self] in
            var pauses = Self.settling[...]
            while true {
                do {
                    try await Task.sleep(for: pauses.popFirst() ?? Self.interval, tolerance: .milliseconds(200))
                } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.look()
                self.onLook()
            }
        }
    }

    func look(at now: Date = .now) {
        readings = readings.filter { now.timeIntervalSince($0.date) < Self.hold } + [(now, read())]
    }

    /// The left edge of the first icon right of `edge` on a display, the leftmost it has been lately.
    func firstIcon(on display: CGRect, rightOf edge: CGFloat) -> CGFloat? {
        readings.flatMap(\.icons).filter { Self.isInMenuBar($0, of: display) && $0.midX > edge }.map(\.minX).min()
    }

    /// Icons share their window level with some floating panels, which are taller than a menu bar. The
    /// last icon may reach a point or two past the display.
    nonisolated static func isInMenuBar(_ frame: CGRect, of display: CGRect) -> Bool {
        abs(frame.minY - display.minY) <= 2 && frame.height <= 50 && frame.width < display.width
            && display.minX <= frame.midX && frame.midX <= display.maxX
    }

    nonisolated static func frames(in windows: [FullScreenDetector.Window]) -> [CGRect] {
        windows.filter { $0.layer == Int(CGWindowLevelForKey(.statusWindow)) }.map(\.bounds)
    }
}

/// How the collapsed bar gives way to the icons on its right. What stands beside it goes to its left side
/// first. Only then does the bar get narrower, by the same on both sides, so it stays under the notch.
struct BarFit: Equatable {
    enum Side { case left, right }

    /// Where the pet, or the notice badge in its place, stands.
    let side: Side
    let width: CGFloat

    /// - Parameters:
    ///   - room: How far right of its middle the bar may reach, or nil when nothing is in its way.
    ///   - width: The width the person set, which the bar never exceeds.
    ///   - minimum: What its content needs. The bar keeps it even when that covers an icon.
    ///   - beside: The room that the pet or the badge takes on the right.
    init(room: CGFloat?, width: CGFloat, minimum: CGFloat, beside: CGFloat) {
        let room = room ?? .infinity
        side = beside == 0 || width / 2 + beside <= room ? .right : .left
        let excess = max(0, (width / 2 - room).rounded(.up))
        self.width = min(width, max(minimum, width - 2 * excess))
    }
}
