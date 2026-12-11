import AppKit
import Darwin

/// The app an agent runs in, such as a terminal, an editor or the Codex app, so a notice can
/// bring it forward. The hook command finds it; Boughmate only ever switches to it.
enum AgentApp {
    /// Bundle identifiers are letters, digits, dots and hyphens; anything else is not one.
    static func isValid(_ identifier: String) -> Bool {
        (1...155).contains(identifier.utf8.count) &&
            identifier.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" }
            && identifier.unicodeScalars.allSatisfy(\.isASCII)
    }

    /// Run inside the hook: the agent started this process, so the first ordinary app among its
    /// parents is the one the agent works in. A session in tmux has no such parent; the
    /// identifier the launching app left in the environment stands in when that app is running.
    static func launching(parent: (pid_t) -> pid_t? = parentProcess,
                          app: (pid_t) -> NSRunningApplication? = { NSRunningApplication(processIdentifier: $0) },
                          environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        var pid = getpid()
        for _ in 0..<32 {
            guard let next = parent(pid) else { break }
            pid = next
            if let found = app(pid), found.activationPolicy == .regular,
               let identifier = found.bundleIdentifier, usable(identifier) {
                return identifier
            }
        }
        guard let identifier = environment["__CFBundleIdentifier"], usable(identifier),
              running(identifier) != nil else { return nil }
        return identifier
    }

    /// The running copy of the app, if it is still open and is not Boughmate itself.
    static func running(_ identifier: String?) -> NSRunningApplication? {
        guard let identifier, usable(identifier) else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .first { $0.activationPolicy == .regular && !$0.isTerminated }
    }

    private static func usable(_ identifier: String) -> Bool {
        isValid(identifier) && !identifier.hasPrefix("io.github.chrouos.boughmate")
    }

    private static func parentProcess(of pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var request = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&request, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let parent = info.kp_eproc.e_ppid
        return parent > 1 ? parent : nil
    }
}
