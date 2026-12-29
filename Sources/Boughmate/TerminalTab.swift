import AppKit

/// The tab an agent runs in, for the terminals that say which tab is in front and can show another.
///
/// Boughmate builds the few Apple events it needs itself instead of running AppleScript. They go to a
/// process that is already running, so none can open a terminal someone has closed, and they never
/// bring up the macOS permission prompt. None of them types into a terminal or reads what is in it.
struct TerminalTab: Equatable, Sendable {
    enum App: String, CaseIterable, Sendable {
        case ghostty = "com.mitchellh.ghostty"
        case terminal = "com.apple.Terminal"
        case iTerm = "com.googlecode.iterm2"
    }

    let app: App
    let tty: String

    init?(appID: String?, tty: String?) {
        guard let app = appID.flatMap(App.init(rawValue:)), let tty, Self.isValid(tty) else { return nil }
        self.app = app
        self.tty = tty
    }

    /// Only a terminal's own device, such as "/dev/ttys002".
    static func isValid(_ tty: String) -> Bool { tty.wholeMatch(of: #//dev/ttys[0-9]{1,6}/#) != nil }

    /// The most a sound or a click waits for the terminal.
    static let timeLimit: TimeInterval = 0.5

    // MARK: Asking the terminal

    /// Whether this tab, or a split in it, is the one on show in the terminal's front window.
    func isInFront() async -> Bool { await asking { isInFront($0) } }

    /// Selects the tab and puts its window in front of the terminal's others.
    func show() async -> Bool { await asking { show($0) } }

    /// What the terminal calls the tab, or nil where it cannot say.
    func title() async -> String? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: Self.sender(to: app).flatMap(title))
            }
        }
    }

    func title(_ send: Sender) -> String? {
        switch app {
        case .ghostty: return send(.get(.first("Gtrm", whose: "Gtty", is: tty).property("pnam")))?.stringValue
        case .terminal: return nil
        case .iTerm:
            let ttys = NSAppleEventDescriptor.every("Trms", of: .every("Trmt", of: .every("cwin"))).property("Stty")
            guard let path = send(.get(ttys))?.path(to: tty), path.count == 3 else { return nil }
            let session = NSAppleEventDescriptor.item(path[2], "Trms", of: .item(path[1], "Trmt", of: .item(path[0], "cwin")))
            return send(.get(session.property("pnam")))?.stringValue
        }
    }

    /// What a title says the agent is about, without the sign in front that spins while it works. Nil when
    /// it names only a folder or a program.
    static func topic(_ title: String, project: String?) -> String? {
        let signs = CharacterSet.symbols.union(.whitespacesAndNewlines).union(.controlCharacters).union(CharacterSet(charactersIn: "·•*"))
        let text = String(title.unicodeScalars.drop { signs.contains($0) }.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(120))
            .trimmingCharacters(in: .whitespaces)
        let plain = ["claude", "claude code", "codex", "zsh", "-zsh", "bash", "-bash", "fish", project?.lowercased()]
        guard !text.isEmpty, !text.hasPrefix("/"), !text.hasPrefix("~"), !text.hasPrefix("…/"), !plain.contains(text.lowercased()) else { return nil }
        return text
    }

    /// Runs off the main thread, since a busy terminal answers late or not at all.
    private func asking(_ question: @escaping @Sendable (Sender) -> Bool) async -> Bool {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: Self.sender(to: app).map(question) ?? false)
            }
        }
    }

    /// One Apple event: a command, what it acts on, and the value a property is set to.
    struct Request {
        let suite: String
        let command: String
        let object: NSAppleEventDescriptor
        var value: NSAppleEventDescriptor?

        static func get(_ object: NSAppleEventDescriptor) -> Request { Request(suite: "core", command: "getd", object: object) }
        static func turnOn(_ property: NSAppleEventDescriptor) -> Request {
            Request(suite: "core", command: "setd", object: property, value: NSAppleEventDescriptor(boolean: true))
        }
    }

    /// Returns the answer, or nil when there is none: refused, too late, or no such thing.
    typealias Sender = (Request) -> NSAppleEventDescriptor?

    func isInFront(_ send: Sender) -> Bool {
        let selected: NSAppleEventDescriptor = switch app {
        case .ghostty: .every("Gtrm", of: .property("GWsT", of: .property("GFWn"))).property("Gtty")
        case .terminal: .property("ttty", of: .property("tcnt", of: .item(1, "cwin")))
        case .iTerm: .every("Trms", of: .property("Crtb", of: .property("Crwn"))).property("Stty")
        }
        return send(.get(selected))?.path(to: tty) != nil
    }

    func show(_ send: Sender) -> Bool {
        switch app {
        case .ghostty:
            return send(Request(suite: "Ghst", command: "Fcus", object: .first("Gtrm", whose: "Gtty", is: tty))) != nil
        case .terminal:
            let ttys = NSAppleEventDescriptor.every("ttab", of: .every("cwin")).property("ttty")
            guard let path = send(.get(ttys))?.path(to: tty), path.count == 2 else { return false }
            let window = NSAppleEventDescriptor.item(path[0], "cwin")
            return send(.turnOn(.item(path[1], "ttab", of: window).property("tbsl"))) != nil &&
                send(.turnOn(window.property("pisf"))) != nil
        case .iTerm:
            let ttys = NSAppleEventDescriptor.every("Trms", of: .every("Trmt", of: .every("cwin"))).property("Stty")
            guard let path = send(.get(ttys))?.path(to: tty), path.count == 3 else { return false }
            let window = NSAppleEventDescriptor.item(path[0], "cwin")
            let tab = NSAppleEventDescriptor.item(path[1], "Trmt", of: window)
            return [.item(path[2], "Trms", of: tab), tab, window].allSatisfy {
                send(Request(suite: "Itrm", command: "slct", object: $0)) != nil
            }
        }
    }

    private static func sender(to app: App) -> Sender? {
        guard let running = AgentApp.running(app.rawValue) else { return nil }
        let target = NSAppleEventDescriptor(processIdentifier: running.processIdentifier)
        let deadline = Date.now.addingTimeInterval(timeLimit)
        return { request in
            let left = deadline.timeIntervalSinceNow
            guard left > 0 else { return nil }
            let event = NSAppleEventDescriptor(eventClass: .code(request.suite), eventID: .code(request.command),
                                               targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                                               transactionID: AETransactionID(kAnyTransactionID))
            event.setParam(request.object, forKeyword: keyDirectObject)
            if let value = request.value { event.setParam(value, forKeyword: keyAEData) }
            let quietly = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
            guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract, quietly], timeout: left),
                  reply.paramDescriptor(forKeyword: keyErrorNumber).map({ $0.int32Value == 0 }) ?? true else { return nil }
            return reply.paramDescriptor(forKeyword: keyDirectObject) ?? .null()
        }
    }

    // MARK: Permission

    enum Permission: Equatable, Sendable {
        case granted, notAsked, refused
    }

    /// What macOS lets Boughmate do with each supported terminal that is open. It says nothing about one
    /// that is not. `prompting` brings up its question for those it has not asked about.
    static func permissions(prompting: Bool) async -> [App: Permission] {
        await withCheckedContinuation { done in
            // The question holds the thread until someone answers it.
            DispatchQueue.global(qos: .userInitiated).async {
                var permissions: [App: Permission] = [:]
                for app in App.allCases {
                    permissions[app] = permission(app, prompting: prompting)
                }
                done.resume(returning: permissions)
            }
        }
    }

    /// Lets macOS ask about one terminal, unless someone has answered already.
    static func ask(_ app: App) async {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                _ = permission(app, prompting: true)
                done.resume()
            }
        }
    }

    private static func permission(_ app: App, prompting: Bool) -> Permission? {
        guard let running = AgentApp.running(app.rawValue) else { return nil }
        let target = NSAppleEventDescriptor(processIdentifier: running.processIdentifier)
        return switch Int(AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, prompting)) {
        case Int(noErr): .granted
        case errAEEventNotPermitted: .refused
        case errAEEventWouldRequireUserConsent: .notAsked
        default: nil
        }
    }
}

private extension FourCharCode {
    static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}

/// The terms AppleScript would write as "tty of every terminal of selected tab of front window".
private extension NSAppleEventDescriptor {
    static func property(_ name: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        specifier("prop", form: "prop", key: NSAppleEventDescriptor(typeCode: .code(name)), of: owner)
    }

    func property(_ name: String) -> NSAppleEventDescriptor { .property(name, of: self) }

    static func every(_ kind: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        var all = FourCharCode.code("all ")
        let ordinal = NSAppleEventDescriptor(descriptorType: .code("abso"), bytes: &all, length: MemoryLayout.size(ofValue: all))
        return specifier(kind, form: "indx", key: ordinal ?? .null(), of: owner)
    }

    static func item(_ index: Int, _ kind: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        specifier(kind, form: "indx", key: NSAppleEventDescriptor(int32: Int32(index)), of: owner)
    }

    static func first(_ kind: String, whose name: String, is value: String) -> NSAppleEventDescriptor {
        let test = NSAppleEventDescriptor.record()
        test.setDescriptor(NSAppleEventDescriptor(enumCode: .code("=   ")), forKeyword: .code("relo"))
        test.setDescriptor(.property(name, of: NSAppleEventDescriptor(descriptorType: .code("exmn"), data: nil) ?? .null()),
                           forKeyword: .code("obj1"))
        test.setDescriptor(NSAppleEventDescriptor(string: value), forKeyword: .code("obj2"))
        return item(1, kind, of: specifier(kind, form: "test", key: test.coerce(toDescriptorType: .code("cmpd")) ?? test, of: .null()))
    }

    private static func specifier(_ kind: String, form: String, key: NSAppleEventDescriptor,
                                  of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: .code(kind)), forKeyword: .code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: .code(form)), forKeyword: .code("form"))
        record.setDescriptor(key, forKeyword: .code("seld"))
        record.setDescriptor(owner, forKeyword: .code("from"))
        return record.coerce(toDescriptorType: .code("obj ")) ?? record
    }

    /// Where a text stands in an answer that lists lists, counted from 1 as Apple events do. Empty when
    /// the answer is the text itself.
    func path(to text: String) -> [Int]? {
        guard descriptorType == typeAEList else { return stringValue == text ? [] : nil }
        for index in 0..<numberOfItems {
            if let rest = atIndex(index + 1)?.path(to: text) { return [index + 1] + rest }
        }
        return nil
    }
}
