import AppKit

/// The Mirror page asks for the camera only while it is open on screen. The checks carry no
/// camera usage description, so a wanted camera reads as missing instead of being opened.
@main
enum MirrorCheck {
    @MainActor
    static func main() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.motion = .off
        let mirror = controller.mirror

        precondition(NotchTab.apps.contains(.mirror) && !controller.pinnedApps.contains(.mirror),
                     "the mirror is in App Manager and not pinned at first")
        precondition(SettingsLanguage.english.text(NotchTab.mirror.title) == "Mirror")
        for app in NotchTab.apps where !controller.pinnedApps.contains(app) { controller.togglePinnedApp(app) }
        precondition(controller.selectorTabs.count == 12 && controller.selectorTabs.last == .appManager,
                     "with every app pinned the selector holds twelve tabs and ends with App Manager")
        precondition(mirror.state == .off, "the camera starts off")

        controller.selectedTab = .mirror
        precondition(mirror.state == .off, "choosing the page while the panel is closed leaves the camera off")
        controller.toggle()
        precondition(mirror.state == .noCamera,
                     "opening the panel on the mirror asks for the camera, and a build that cannot ask has none")
        controller.selectedTab = .timer
        precondition(mirror.state == .off, "another tab turns the camera off")
        controller.selectedTab = .mirror
        precondition(mirror.state == .noCamera, "coming back asks again")
        controller.toggle()
        precondition(mirror.state == .off && controller.selectedTab == .timer,
                     "collapsing the panel turns the camera off and returns to the page before the mirror")
        controller.toggle()
        precondition(mirror.state == .off, "opening the panel again leaves the camera off")
        controller.toggle()
        controller.open(.mirror)
        precondition(mirror.state == .noCamera, "opening straight to the mirror asks for the camera")
        controller.toggle()
        precondition(mirror.state == .off)

        print("Mirror checks passed")
    }
}
