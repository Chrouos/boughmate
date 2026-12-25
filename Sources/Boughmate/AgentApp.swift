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

    /// Run inside the hook: the terminal the agent works in, such as "/dev/ttys002". The hook itself may have
    /// none, so this is the first one among its parents.
    static func tty(parent: (pid_t) -> pid_t? = parentProcess, device: (pid_t) -> String? = terminalDevice) -> String? {
        var pid: pid_t? = getpid()
        for _ in 0..<32 {
            guard let current = pid else { return nil }
            if let found = device(current) { return TerminalTab.isValid(found) ? found : nil }
            pid = parent(current)
        }
        return nil
    }

    private static func parentProcess(of pid: pid_t) -> pid_t? {
        guard let parent = process(pid)?.kp_eproc.e_ppid else { return nil }
        return parent > 1 ? parent : nil
    }

    private static func terminalDevice(of pid: pid_t) -> String? {
        // -1 stands for no terminal.
        guard let device = process(pid)?.kp_eproc.e_tdev, device != -1, let name = devname(device, S_IFCHR) else { return nil }
        return "/dev/" + String(cString: name)
    }

    private static func process(_ pid: pid_t) -> kinfo_proc? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var request = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&request, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }
}
