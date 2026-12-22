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

        // The space each display shows decides, whichever app is active on the other one.
        func display(_ id: String, type: Int) -> [String: Any] {
            ["Display Identifier": id, "Current Space": ["type": type]]
        }
        let two = [display("video", type: 4), display("desk", type: 0)]
        precondition(FullScreenDetector.showsFullScreenSpace(display: "video", in: two) &&
                     !FullScreenDetector.showsFullScreenSpace(display: "desk", in: two),
                     "only the display showing the full-screen space is covered")
        precondition(FullScreenDetector.showsFullScreenSpace(display: "desk", in: [display("Main", type: 4)]),
                     "displays sharing their spaces are covered together")
        precondition(!FullScreenDetector.showsFullScreenSpace(display: "video", in: []), "without an answer nothing is covered")
        print("Full-screen checks passed")
    }
}
