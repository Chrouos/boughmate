import AppKit

/// One executable for everything: the app, and the commands Codex and Claude Code run as their hooks
/// and status line. With the fan flag it is the helper that sets the fans as root.
@main
enum Boughmate {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.count == 2, arguments[0] == FanHelper.flag {
            FanHelper.run(socketPath: arguments[1])
            return
        }
        if arguments == [ClaudeUsage.flag] ||
            (arguments.count == 3 && arguments[0] == ClaudeUsage.flag && arguments[1] == ClaudeUsage.chainFlag) {
            ClaudeUsage.runStatusLine(input: FileHandle.standardInput.readDataToEndOfFile(),
                                      chained: arguments.count == 3 ? arguments[2] : nil)
            return
        }
        if CommandLine.arguments.count == 2,
           let source = NotchNotice.Source.allCases.first(where: { $0.flag == CommandLine.arguments[1] }) {
            let input = FileHandle.standardInput.readDataToEndOfFile()
            if AgentApproval.isApprovalRequest(input) {
                FileHandle.standardOutput.write(AgentApproval.runHook(source: source, input: input))
            } else if let report = AgentReport(source: source, input: input) {
                report.send()
                print("{}")
            } else {
                NotchNotice.postEvent(from: source, input: input)
                print("{}")
            }
            return
        }
        let enabled = NotchNotice.Source.allCases.filter { UserDefaults.standard.bool(forKey: "notifications." + $0.rawValue) }
        for source in HookSetup.repairMovedCommands(enabledSources: enabled) {
            NotchController.noteHooksWritten(for: source, in: .standard)
        }
        let app = NSApplication.shared
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "png")
            ?? Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("AppIcon.png"),
           let icon = NSImage(contentsOf: iconURL) {
            app.applicationIconImage = icon
        }
        let controller = NotchController(buildRevision: BuildRevision.current)
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
