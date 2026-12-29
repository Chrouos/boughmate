import Foundation

enum NoticeStyle: String, CaseIterable {
    case glass, fade, slide, spring, still

    var title: String {
        switch self {
        case .glass: "玻璃反光"
        case .fade: "柔和淡入"
        case .slide: "俐落滑入"
        case .spring: "微彈展開"
        case .still: "靜態"
        }
    }
}

struct NotchNotice: Equatable {
    enum Source: String, CaseIterable {
        case codex, claude

        var name: String { self == .codex ? "Codex" : "Claude" }
        /// The product's name, where there is room for it.
        var fullName: String { self == .codex ? "Codex" : "Claude Code" }
        var icon: String { self == .codex ? "terminal.fill" : "asterisk" }
        /// The lighter glyph beside a quota.
        var usageIcon: String { self == .codex ? "terminal" : "asterisk" }
        var flag: String { "--\(rawValue)-notify" }
    }

    enum Kind: String, Decodable {
        case reply = "Stop"
        case approval = "PermissionRequest"
        /// Boughmate's own: a quota that was nearly spent has reset. Never taken from a hook.
        case quotaReset = "BoughmateQuotaReset"

        /// The kinds a hook may report.
        init?(hookEvent: String) {
            guard let kind = Kind(rawValue: hookEvent), kind != .quotaReset else { return nil }
            self = kind
        }
    }

    let id: String
    let source: Source
    let date: Date

    var kind: Kind = .reply
    /// The name of the folder the agent works in, so notices from several projects can be told apart.
    var project: String?
    /// The same folder with the one it is in, such as "Documents/website", or "~" for the home folder.
    var folder: String?
    /// The bundle identifier of the app the agent runs in, when the hook found one.
    var appID: String?
    /// The terminal it runs in there, such as "/dev/ttys002", which tells the app's tabs apart.
    var tty: String?
    /// No sound and no banner of its own, only the badge: it arrived during a meeting, or the person may be
    /// looking at the agent's tab.
    var isQuiet = false

    /// `form` is what the request behind it asks for, when that is more than a yes or no.
    func title(in language: SettingsLanguage, form: ApprovalForm? = nil) -> String {
        if kind == .approval, let form { return source.name + " " + language.text(form.title) }
        return switch kind {
        case .reply: language.format("%@ 已回覆", source.name)
        case .approval: language.format("%@ 等待批准", source.name)
        case .quotaReset: language.format("%@ 額度已重設", source.name)
        }
    }

    var badgeID: String { source.rawValue + ":" + kind.rawValue + ":" + id }
    var turnID: String { source.rawValue + ":" + id }
    /// Ids are "session:turn"; a later event from the same session supersedes this one.
    var sessionID: String {
        source.rawValue + ":" + (id.split(separator: ":", maxSplits: 1).first.map(String.init) ?? id)
    }

    /// Every hook on this Mac posts here; the checks use a name of their own to hear only themselves.
    static var agentEvent = Notification.Name("local.boughmate.codex.completed")
    static let projectNameLimit = 80

    /// The last path component of the agent's working folder, or nil when there is none to show.
    static func projectName(fromWorkingDirectory path: String?) -> String? {
        guard let path, path.hasPrefix("/") else { return nil }
        let folder = URL(fileURLWithPath: path).standardizedFileURL
        // The home folder or the disk root names no project.
        guard folder.path != "/", folder.path != URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        else { return nil }
        let name = folder.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : String(name.prefix(projectNameLimit))
    }

    /// The working folder as the banner shows it: with its parent, so a plain name still says where it is.
    static func folderName(fromWorkingDirectory path: String?, home: String = NSHomeDirectory()) -> String? {
        guard let path, path.hasPrefix("/") else { return nil }
        let folder = URL(fileURLWithPath: path).standardizedFileURL
        let home = URL(fileURLWithPath: home).standardizedFileURL.path
        if folder.path == home { return "~" }
        guard let name = projectName(fromWorkingDirectory: path) else { return nil }
        let parent = folder.deletingLastPathComponent()
        if parent.path == "/" { return "/" + name }
        return (parent.path == home ? "~" : String(parent.lastPathComponent.prefix(projectNameLimit))) + "/" + name
    }

    static func postEvent(from source: Source, input: Data) {
        guard let info = eventInfo(from: source, input: input, app: AgentApp.launching(), tty: AgentApp.tty()) else { return }
        post(info)
    }

    static func post(_ info: [String: String]) {
        DistributedNotificationCenter.default().postNotificationName(
            agentEvent, object: nil, userInfo: info, deliverImmediately: true
        )
    }

    /// The subagents Claude Code says still run in the background as a turn ends.
    private static func backgroundHelpers(_ input: Data) -> [String] {
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any]
        return (object?["background_tasks"] as? [[String: Any]] ?? []).compactMap { task in
            guard task["type"] as? String == "subagent", let id = task["id"] as? String,
                  !id.isEmpty, id.utf8.count <= 256, !id.contains(",") else { return nil }
            return id
        }
    }

    /// The subagents a prompt reports on. Claude Code wakes its agent with one that begins with this tag, and
    /// tells of a subagent someone stopped in no other way. A prompt that a person wrote is not looked into.
    private static func endedHelpers(_ input: Data) -> [String] {
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any]
        guard let prompt = object?["prompt"] as? String, prompt.hasPrefix("<task-notification>") else { return [] }
        return prompt.matches(of: #/<task-id>([A-Za-z0-9_-]{1,256})</task-id>/#).prefix(AgentSession.helperLimit).map { String($0.output.1) }
    }

    /// What the app needs from a hook event, or nil for an event it does not read. Codex
    /// identifies each turn; Claude Code only identifies the session, so each of its events is unique.
    static func eventInfo(from source: Source, input: Data, app: String?, tty: String? = nil) -> [String: String]? {
        struct HookEvent: Decodable {
            let hook_event_name: String
            let session_id: String
            let turn_id: String?
            /// The same for Claude Code.
            let prompt_id: String?
            let cwd: String?
            let agent_id: String?
        }
        guard let event = try? JSONDecoder().decode(HookEvent.self, from: input),
              !event.session_id.isEmpty, event.session_id.utf8.count <= 256 else { return nil }
        let kind = Kind(hookEvent: event.hook_event_name)
        guard kind != nil || ["UserPromptSubmit", "Interrupt", "StopFailure", "SessionEnd"].contains(event.hook_event_name)
        else { return nil }
        // A Codex subagent gets a prompt of its own, in the session of its agent.
        if event.hook_event_name == "UserPromptSubmit", event.agent_id != nil { return nil }
        var info = ["kind": event.hook_event_name, "source": source.rawValue, "session": event.session_id]
        if let project = projectName(fromWorkingDirectory: event.cwd) { info["project"] = project }
        if let folder = folderName(fromWorkingDirectory: event.cwd) { info["folder"] = folder }
        if let app { info["app"] = app }
        if let tty, TerminalTab.isValid(tty) { info["tty"] = tty }
        if kind == .approval, let agent = event.agent_id, agent.utf8.count <= 256 { info["agent"] = agent }
        if event.agent_id == nil, let turn = event.turn_id ?? event.prompt_id, !turn.isEmpty, turn.utf8.count <= 256 { info["turn"] = turn }
        if event.hook_event_name == "UserPromptSubmit" {
            let ended = endedHelpers(input)
            if !ended.isEmpty { info["ended"] = ended.joined(separator: ",") }
        }
        if kind == .reply {
            let helpers = backgroundHelpers(input)
            if !helpers.isEmpty { info["helpers"] = helpers.joined(separator: ",") }
        }
        guard kind != nil else { return info }
        let turn: String
        switch source {
        case .codex:
            guard let id = event.turn_id, !id.isEmpty else { return nil }
            turn = id
        case .claude:
            turn = event.turn_id.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        }
        info["id"] = "\(event.session_id):\(turn)"
        return info
    }
}

/// The notice on show, and the ones waiting behind it.
///
/// One notice shows at a time. Approvals come first, because an agent is blocked until someone
/// answers; a reply from another session waits instead of covering an approval that has not been
/// seen. A newer event from the same session replaces the older one, since only the session's
/// latest state still matters. Closing or reading the notice on show brings up the next one.
/// A quiet notice closes no banner, card or opened notice: it waits until that is gone, and an
/// approval no longer than that. Only a request the notch can answer opens its card over a banner.
struct NotchNotices {
    private(set) var visible: NotchNotice?
    private(set) var unread: NotchNotice?
    private(set) var isReviewing = false
    /// Notices not yet seen, most important first.
    private(set) var waiting: [NotchNotice] = []
    private var completedIDs: [String] = []
    static let waitingLimit = 8
    /// Whether news opens a banner by itself, unless it is quiet.
    var opensBanners = true {
        didSet { showApprovalFirst() }
    }

    /// The notice on show, read or not.
    var current: NotchNotice? { visible ?? unread }
    /// The notice the pet carries: the one on show, until the person opens it.
    var mail: NotchNotice? { isReviewing ? nil : current }

    /// `answerable` names the sessions whose request the notch can still answer, `begun` those whose
    /// question already has a choice.
    @discardableResult
    mutating func receive(_ notice: NotchNotice, answerable: Set<String> = [], begun: Set<String> = []) -> Bool {
        // Codex names approvals by turn, so one that matches an unread approval is a later request.
        guard !completedIDs.contains(notice.turnID), visible?.badgeID != notice.badgeID,
              notice.kind == .approval || unread?.badgeID != notice.badgeID, !waiting.contains(where: { $0.badgeID == notice.badgeID })
        else { return false }
        if notice.kind != .approval {
            completedIDs.append(notice.turnID)
            if completedIDs.count > 256 { completedIDs.removeFirst() }
        }
        waiting.removeAll { $0.sessionID == notice.sessionID }
        place(notice, answerable: answerable, begun: begun)
        return true
    }

    /// Puts a new notice on show, or behind the one there.
    private mutating func place(_ notice: NotchNotice, answerable: Set<String>, begun: Set<String>) {
        if let current, current.sessionID != notice.sessionID {
            // A notice the person has opened is read, so a new one may take its place. Not so a request
            // they opened to answer: what they chose so far would be lost.
            let holdsRequest = current.kind == .approval &&
                (begun.contains(current.sessionID) || (isReviewing ? answerable.contains(current.sessionID) : notice.kind != .approval))
            let holdsQuiet = notice.isQuiet &&
                (isReviewing || hasOwnBanner || visible.map { answerable.contains($0.sessionID) } == true)
            // An approval behind this banner is next, so other replies line up after it.
            let holdsTurn = !isReviewing && notice.kind != .approval && waiting.first?.kind == .approval
            guard !holdsRequest, !holdsQuiet, !holdsTurn else { return enqueue(notice) }
            if !isReviewing { enqueue(current) }
        }
        visible = notice
        unread = nil
        isReviewing = false
        showApprovalFirst()
    }

    /// Whether the notice on show opened a banner by itself.
    var hasOwnBanner: Bool { opensBanners && visible.map { !$0.isQuiet } == true }

    /// An approval lets the banner or the opened notice of a reply finish, and nothing else.
    private mutating func showApprovalFirst() {
        guard let current, current.kind != .approval, !isReviewing, !hasOwnBanner, waiting.first?.kind == .approval else { return }
        visible = nil
        unread = nil
        showNext()
        enqueue(current)
    }

    /// Lets a notice that came in quietly be heard after all. False when it has gone, or was heard already.
    mutating func announce(_ notice: NotchNotice, answerable: Set<String> = [], begun: Set<String> = []) -> Bool {
        guard notice.isQuiet else { return false }
        if visible == notice {
            visible?.isQuiet = false
        } else if unread == notice {
            unread?.isQuiet = false
        } else if let index = waiting.firstIndex(of: notice) {
            var heard = waiting.remove(at: index)
            heard.isQuiet = false
            place(heard, answerable: answerable, begun: begun)
        } else {
            return false
        }
        return true
    }

    mutating func expire() {
        if let visible, !isReviewing {
            unread = visible
            self.visible = nil
            showApprovalFirst()
            showHeldReply()
        } else {
            visible = nil
            isReviewing = false
            showNext()
        }
    }

    /// Drops replies that arrived at or before the cutoff.
    /// A notice the person has opened stays until they close it. An approval stays until its
    /// session moves on, since the agent is blocked until someone answers.
    mutating func forget(arrivedThrough cutoff: Date) {
        func expires(_ notice: NotchNotice) -> Bool { notice.kind != .approval && notice.date <= cutoff }
        if let visible, !isReviewing, expires(visible) { self.visible = nil }
        if let unread, expires(unread) { self.unread = nil }
        waiting.removeAll(where: expires)
        if visible == nil && unread == nil { showNext() }
    }

    /// The arrival of the oldest reply that can still expire.
    var oldestForgettableDate: Date? {
        ([isReviewing ? nil : visible, unread] + waiting).compactMap { $0 }
            .filter { $0.kind != .approval }.map(\.date).min()
    }

    /// Drops the approval a session asked for once the session moves on: a new prompt, an
    /// interrupt or its end means someone answered it, or no answer is needed any more.
    /// Returns whether anything changed.
    @discardableResult
    mutating func settleApproval(session: String) -> Bool {
        func settled(_ notice: NotchNotice?) -> Bool { notice?.kind == .approval && notice?.sessionID == session }
        let before = (visible, unread, waiting.count)
        if settled(visible) {
            visible = nil
            isReviewing = false
        }
        if settled(unread) { unread = nil }
        waiting.removeAll { settled($0) }
        guard before.0 != visible || before.1 != unread || before.2 != waiting.count else { return false }
        if visible == nil && unread == nil { showNext() }
        return true
    }

    /// Puts the notice on show away and brings up the next one.
    mutating func dismiss() {
        visible = nil
        unread = nil
        isReviewing = false
        showNext()
    }

    mutating func open() {
        if isReviewing {
            expire()
            return
        }
        guard visible != nil else {
            reopen()
            return
        }
        unread = nil
        isReviewing = true
    }

    /// Brings a waiting notice from this session on show, opened, as if the person had picked it.
    mutating func review(session: String, answerable: Set<String> = []) {
        if current?.sessionID == session {
            visible = current
        } else {
            guard let index = waiting.firstIndex(where: { $0.sessionID == session }) else { return }
            let picked = waiting.remove(at: index)
            if let current, !isReviewing || answerable.contains(current.sessionID) { enqueue(current) }
            visible = picked
        }
        unread = nil
        isReviewing = true
    }

    /// The request the person opened is out of the notch's hands. What is left of its notice is news again.
    mutating func unopen(session: String) {
        if visible?.sessionID == session { isReviewing = false }
    }

    /// Lets a waiting request the notch can answer go before a notice it can only show.
    mutating func showAnswerable(_ answerable: Set<String>) {
        guard let current, !isReviewing, !answerable.contains(current.sessionID),
              let index = waiting.firstIndex(where: { $0.kind == .approval && answerable.contains($0.sessionID) }) else { return }
        visible = waiting.remove(at: index)
        unread = nil
        enqueue(current)
    }

    mutating func reopen() {
        guard visible == nil, let unread else { return }
        self.unread = nil
        visible = unread
        isReviewing = true
    }

    /// A reply that lined up behind an approval has yet to open its banner once the approval is settled.
    private mutating func showHeldReply() {
        guard visible == nil, let unread, unread.kind != .approval,
              let index = waiting.firstIndex(where: { !$0.isQuiet && $0.kind != .approval && $0.date > unread.date }) else { return }
        visible = waiting.remove(at: index)
        self.unread = nil
        enqueue(unread)
    }

    private mutating func showNext() {
        guard visible == nil, unread == nil, !waiting.isEmpty else { return }
        // A quiet one has no banner to show, so it lets those of its kind that have one go first.
        let kind = waiting[0].kind
        let next = waiting.firstIndex { !$0.isQuiet && ($0.kind == .approval) == (kind == .approval) } ?? 0
        visible = waiting.remove(at: next)
    }

    /// Approvals first, then newest first; past the limit the oldest replies go first.
    private mutating func enqueue(_ notice: NotchNotice) {
        waiting.removeAll { $0.sessionID == notice.sessionID }
        waiting.append(notice)
        waiting.sort { lhs, rhs in
            lhs.kind != rhs.kind ? lhs.kind == .approval : lhs.date > rhs.date
        }
        if waiting.count > Self.waitingLimit { waiting.removeLast(waiting.count - Self.waitingLimit) }
    }
}
