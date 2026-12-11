import AppKit

@main
enum Boughmate {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == [ClaudeUsage.flag] ||
            (arguments.count == 3 && arguments[0] == ClaudeUsage.flag && arguments[1] == ClaudeUsage.chainFlag) {
            ClaudeUsage.runStatusLine(input: FileHandle.standardInput.readDataToEndOfFile(),
                                      chained: arguments.count == 3 ? arguments[2] : nil)
            return
        }
        if CommandLine.arguments.count == 2,
           let source = NotchNotice.Source.allCases.first(where: { $0.flag == CommandLine.arguments[1] }) {
            NotchNotice.postEvent(from: source, input: FileHandle.standardInput.readDataToEndOfFile())
            print("{}")
            return
        }
        let enabled = NotchNotice.Source.allCases.filter { UserDefaults.standard.bool(forKey: "notifications." + $0.rawValue) }
        HookSetup.repairMovedCommands(enabledSources: enabled)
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
