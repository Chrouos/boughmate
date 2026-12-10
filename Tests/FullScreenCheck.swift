import CoreGraphics
import Foundation

/// The full-screen test reads only window layers and bounds, so it can run on sample window lists.
@main
enum FullScreenCheck {
    static func main() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let app: pid_t = 42
        let menuBar = FullScreenDetector.Window(ownerPID: 1, layer: Int(CGWindowLevelForKey(.mainMenuWindow)),
                                                bounds: CGRect(x: 0, y: 0, width: 1512, height: 33))
        let covering = FullScreenDetector.Window(ownerPID: app, layer: 0, bounds: screen)
        let belowCamera = FullScreenDetector.Window(ownerPID: app, layer: 0,
                                                    bounds: CGRect(x: 0, y: 32, width: 1512, height: 950))
        let zoomed = FullScreenDetector.Window(ownerPID: app, layer: 0,
                                               bounds: CGRect(x: 0, y: 33, width: 1512, height: 949))
        let otherScreenMenuBar = FullScreenDetector.Window(ownerPID: 1, layer: menuBar.layer,
                                                           bounds: CGRect(x: 1512, y: 0, width: 1920, height: 30))

        func covers(_ windows: [FullScreenDetector.Window], pid: pid_t = app) -> Bool {
            FullScreenDetector.covers(screen: screen, topInset: 32, frontmostPID: pid, windows: windows)
        }
        precondition(covers([covering]), "a window over the whole display is full screen")
        precondition(covers([belowCamera, otherScreenMenuBar]), "a full-screen window may stop below the camera")
        precondition(!covers([zoomed, menuBar]), "a zoomed window beside the menu bar is not full screen")
        precondition(!covers([covering], pid: 7), "only the frontmost app's windows count")
        precondition(!covers([]), "an empty desktop is not full screen")
        let panel = FullScreenDetector.Window(ownerPID: app, layer: 3, bounds: screen)
        precondition(!covers([panel]), "floating panels do not count as full-screen windows")
        print("Full-screen checks passed")
    }
}
