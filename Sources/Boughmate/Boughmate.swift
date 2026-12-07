import AppKit

@main
enum Boughmate {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        if let iconURL = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("AppIcon.png"),
           let icon = NSImage(contentsOf: iconURL) {
            app.applicationIconImage = icon
        }
        let controller = NotchController(buildRevision: BuildRevision.current)
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
