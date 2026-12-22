import AppKit

/// Tells whether a full-screen app or video covers a display, so the notch can step aside.
///
/// macOS knows which displays show a full-screen space, whichever app is active. Games and players
/// that cover the display without a space of their own are found by their windows. Neither needs
/// Screen Recording permission, and both are read when the active space or app changes rather than
/// on a timer.
enum FullScreenDetector {
    struct Window {
        let ownerPID: pid_t
        let layer: Int
        let bounds: CGRect
    }

    static func isFullScreen(on screen: NSScreen, frontmostPID: pid_t? = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                             windows: @autoclosure () -> [Window] = onScreenWindows()) -> Bool {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let display = persistentID(for: number), showsFullScreenSpace(display: display, in: managedDisplays()) { return true }
        guard let frontmostPID, frontmostPID != ProcessInfo.processInfo.processIdentifier else { return false }
        return covers(screen: bounds(of: screen), topInset: screen.safeAreaInsets.top,
                      frontmostPID: frontmostPID, windows: windows())
    }

    /// Whether the display's current space belongs to a full-screen app, or to two side by side.
    /// While the displays share their spaces, one entry named "Main" stands for all of them.
    static func showsFullScreenSpace(display: String, in displays: [[String: Any]]) -> Bool {
        let entry = displays.first { $0["Display Identifier"] as? String == display }
            ?? displays.first { $0["Display Identifier"] as? String == "Main" }
        return (entry?["Current Space"] as? [String: Any])?["type"] as? Int == fullScreenSpaceType
    }

    private static let fullScreenSpaceType = 4

    /// Each display with its current space. There is no public way to ask, and the window list
    /// cannot tell on a display with a camera housing: macOS 27 lists the menu bar there even while
    /// it is hidden. Empty if a later macOS drops the call, which leaves the windows to decide.
    private static func managedDisplays() -> [[String: Any]] {
        typealias Connection = @convention(c) () -> Int32
        typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let connection = dlsym(library, "CGSMainConnectionID"),
              let copySpaces = dlsym(library, "CGSCopyManagedDisplaySpaces") else { return [] }
        let spaces = unsafeBitCast(copySpaces, to: CopySpaces.self)(unsafeBitCast(connection, to: Connection.self)())
        return spaces?.takeRetainedValue() as? [[String: Any]] ?? []
    }

    /// The display's UUID, which stays the same when it is plugged in again.
    static func persistentID(for displayNumber: NSNumber) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayNumber.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// An app that covers the display itself hides the menu bar and has a window over the whole
    /// display; on a display with a camera housing the window may stop below it.
    static func covers(screen: CGRect, topInset: CGFloat, frontmostPID: pid_t, windows: [Window]) -> Bool {
        let menuBarLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        let showsMenuBar = windows.contains { window in
            window.layer == menuBarLayer && window.bounds.intersects(screen) && window.bounds.minY <= screen.minY + 1
        }
        guard !showsMenuBar else { return false }
        return windows.contains { window in
            window.ownerPID == frontmostPID && window.layer == 0 &&
                abs(window.bounds.minX - screen.minX) <= 1 && abs(window.bounds.width - screen.width) <= 1 &&
                abs(window.bounds.maxY - screen.maxY) <= 1 && window.bounds.height >= screen.height - topInset - 1
        }
    }

    /// The display's frame in window-list coordinates, which start at the top left of the main display.
    static func bounds(of screen: NSScreen) -> CGRect {
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        return CGRect(x: screen.frame.minX, y: mainHeight - screen.frame.maxY,
                      width: screen.frame.width, height: screen.frame.height)
    }

    static func onScreenWindows() -> [Window] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
                    .flatMap({ CGRect(dictionaryRepresentation: $0 as CFDictionary) }) else { return nil }
            return Window(ownerPID: pid, layer: layer, bounds: bounds)
        }
    }
}
