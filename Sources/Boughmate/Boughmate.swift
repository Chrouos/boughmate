import AppKit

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
