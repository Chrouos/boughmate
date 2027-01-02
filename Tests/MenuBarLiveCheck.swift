import AppKit

/// Tucks this Mac's own menu bar icons away for a few seconds and puts them back, with the same code as the
/// app, and prints how many are seen at each step. Not part of the default checks, since it changes what the
/// person at this Mac sees. Run it with `bash Tests/run.sh MenuBarLiveCheck`, and keep the pointer out of the
/// menu bar meanwhile.
///
/// Every way out puts the icons back, also Control-C: macOS removes the items of a process that has ended.
/// Its places and its state are its own, not those of an installed Boughmate.
@main
enum MenuBarLiveCheck {
    private static let names = (arrow: "BoughmateLiveCheckArrow", line: "BoughmateLiveCheckLine")

    @MainActor
    static func main() async {
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = "Boughmate.check." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        forgetPlaces()
        var failures = 0
        func check(_ passed: Bool, _ name: String) {
            print("\(passed ? "PASS" : "FAIL") \(name)")
            if !passed { failures += 1 }
        }

        let before = icons("before")
        giveWay(before)
        // First where the app puts the two by itself, and then near the right end, where there is more to tuck.
        for spots in [nil, [250]] as [[CGFloat]?] {
            print(spots == nil ? "\nAt the left end of the icons" : "\nNear the right end")
            var tuck: MenuBarTuck!
            var bar = MenuBarTuckItems.bar(names: names, language: { .english }, click: { tuck.click() })
            if let spots { bar.spots = { spots } }
            tuck = MenuBarTuck(defaults: defaults)
            tuck.start(on: bar)
            tuck.setOn(true)
            // Long enough to try every spot.
            await pause(9)
            let arranged = icons("turned on")
            check(bar.isSeen(), "the arrow and the line are seen")
            guard let frames = bar.frames() else {
                check(false, "the arrow and the line have frames")
                tuck.setOn(false)
                continue
            }
            print("  arrow \(text(frames.arrow)), line \(text(frames.line))")
            check(frames.line.midX < frames.arrow.midX, "the line is left of the arrow")
            let others = arranged.filter { icon in ![frames.arrow, frames.line].contains { abs($0.midX - icon.midX) <= 4 } }
            // The two need room as well. In a full menu bar macOS hides what no longer fits beside them.
            let lost = before.count - others.count
            check(lost <= 2, "turning it on leaves the icons there, but for what the two displace (\(others.count) beside the two, \(before.count) before)")

            tuck.click()
            await pause(1.5)
            let tucked = icons("tucked"), arrow = frames.arrow
            check(tuck.state == .tucked && !tucked.contains { $0.midX < arrow.minX - 4 }, "nothing left of the arrow is seen")
            check(tucked.contains { abs($0.midX - arrow.midX) <= 4 }, "the arrow stays where it was")

            tuck.click()
            await pause(1.5)
            check(icons("shown").count == arranged.count, "another click brings all of them back")
            await pause(11)
            check(tuck.state == .tucked, "they tuck themselves away after 10 seconds, unless the pointer is in the menu bar or a menu is open")

            tuck.setOn(false)
            await pause(1.5)
            let after = icons("turned off while tucked")
            check(after.count == before.count && !bar.isSeen(), "everything is back and the two are gone")
            check(bar.hasPlace(), "the places are kept for the next time")
            forgetPlaces()
        }

        defaults.removePersistentDomain(forName: suite)
        print(failures == 0 ? "\nThe live menu bar check passed" : "\n\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    /// The icons seen on the display that has the least room, from left to right.
    @MainActor
    private static func icons(_ step: String) -> [CGRect] {
        let display = NSScreen.screens.max { $0.safeAreaInsets.top < $1.safeAreaInsets.top }.map(FullScreenDetector.bounds) ?? .zero
        let seen = MenuBarIcons.frames(in: FullScreenDetector.onScreenWindows())
            .filter { MenuBarIcons.isInMenuBar($0, of: display) }.sorted { $0.minX < $1.minX }
        print("  \(step): \(seen.count) icons at x \(seen.map { "\(Int($0.minX))" }.joined(separator: " "))")
        return seen
    }

    /// What is left of the icons for a Boughmate that runs now, whichever version it is.
    @MainActor
    private static func giveWay(_ icons: [CGRect]) {
        guard let first = icons.first?.minX else { return }
        let level = Int(CGWindowLevelForKey(.mainMenuWindow)) + 3
        for bar in FullScreenDetector.onScreenWindows() where bar.layer == level && bar.bounds.minY <= 2 && bar.bounds.height < 100 {
            let over = bar.bounds.maxX - first
            print("  a collapsed bar reaches x \(Int(bar.bounds.maxX)), \(over > 0 ? "\(Int(over)) over" : "\(Int(-over)) short of") the first icon")
        }
    }

    private static func text(_ frame: CGRect) -> String { "x \(Int(frame.minX)) to \(Int(frame.maxX))" }

    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private static func forgetPlaces() {
        for name in [names.arrow, names.line] { UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position " + name) }
    }
}
