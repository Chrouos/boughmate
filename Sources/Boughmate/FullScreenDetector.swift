import AppKit

/// Tells whether a full-screen app or video covers a display, so the notch can step aside.
///
/// It reads only window owners, layers and bounds, which macOS shares without Screen Recording
/// permission, and runs when the active space or app changes rather than on a timer.
enum FullScreenDetector {
    struct Window {
        let ownerPID: pid_t
        let layer: Int
        let bounds: CGRect
    }

    static func isFullScreen(on screen: NSScreen, frontmostPID: pid_t? = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                             windows: [Window] = onScreenWindows()) -> Bool {
        guard let frontmostPID, frontmostPID != ProcessInfo.processInfo.processIdentifier else { return false }
        return covers(screen: bounds(of: screen), topInset: screen.safeAreaInsets.top,
                      frontmostPID: frontmostPID, windows: windows)
    }

    /// A full-screen space hides the menu bar and gives the app a window over the whole display;
    /// on a display with a camera housing the window may stop below it.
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
