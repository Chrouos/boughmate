import Foundation

enum NoticeStyle: String, CaseIterable {
    case glass, fade, slide, spring, still

    var usesTranslation: Bool { self == .glass || self == .slide || self == .spring }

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

/// A macOS system sound for an event, or silence.
enum AlertSound: String, CaseIterable {
    case none, pop, ping, glass, tink, purr, hero, submarine, bottle

    var title: String {
        switch self {
        case .none: "無"
        case .pop: "啵"
        case .ping: "叮"
        case .glass: "玻璃"
        case .tink: "輕敲"
        case .purr: "呼嚕"
        case .hero: "英雄"
        case .submarine: "潛水艇"
        case .bottle: "瓶子"
        }
    }

    /// The file name under /System/Library/Sounds.
    var systemName: String? { self == .none ? nil : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// The events that can make a sound, each with its own choice in Notifications settings.
enum AlertEvent: String, CaseIterable {
    case approval, reply, timer

    var title: String {
        switch self {
        case .approval: "需要批准"
        case .reply: "回覆完成"
        case .timer: "計時器時間到"
        }
    }

    var defaultSound: AlertSound {
        switch self {
        case .approval: .ping
        case .reply: .pop
        case .timer: .glass
        }
    }

    var defaultsKey: String { "notifications.sound.\(rawValue)" }
}

struct NotchNotice: Equatable {
    enum Source: String, CaseIterable {
        case codex, claude

        var name: String { self == .codex ? "Codex" : "Claude" }
        var icon: String { self == .codex ? "terminal.fill" : "asterisk" }
        var flag: String { "--\(rawValue)-notify" }
    }

    enum Kind: String, Decodable {
        case reply = "Stop"
        case approval = "PermissionRequest"
    }

    let id: String
    let source: Source
    let date: Date

    var kind: Kind = .reply
    /// The name of the folder the agent works in, so notices from several projects can be told apart.
    var project: String?

    func title(in language: SettingsLanguage) -> String {
        language.format(kind == .reply ? "%@ 已回覆" : "%@ 等待批准", source.name)
    }

    var badgeID: String { source.rawValue + ":" + kind.rawValue + ":" + id }
    var turnID: String { source.rawValue + ":" + id }
    /// Ids are "session:turn"; a later event from the same session supersedes this one.
    var sessionID: String {
        source.rawValue + ":" + (id.split(separator: ":", maxSplits: 1).first.map(String.init) ?? id)
    }

    static let agentEvent = Notification.Name("local.boughmate.codex.completed")
    static let projectNameLimit = 80

    static func postCodexEvent(input: Data) { postEvent(from: .codex, input: input) }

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

    /// Codex identifies each turn; Claude Code only identifies the session, so each of its events is unique.
    static func postEvent(from source: Source, input: Data) {
        struct HookEvent: Decodable {
            let hook_event_name: String
            let session_id: String
            let turn_id: String?
            let cwd: String?
        }
        guard let event = try? JSONDecoder().decode(HookEvent.self, from: input),
              !event.session_id.isEmpty, event.session_id.utf8.count <= 256 else { return }
        let kind = Kind(rawValue: event.hook_event_name)
        guard kind != nil || ["UserPromptSubmit", "Interrupt", "SessionEnd"].contains(event.hook_event_name)
        else { return }
        var info = ["kind": event.hook_event_name, "source": source.rawValue, "session": event.session_id]
        if kind == nil {
            DistributedNotificationCenter.default().postNotificationName(
                agentEvent, object: nil, userInfo: info, deliverImmediately: true
            )
            return
        }
        let turn: String
        switch source {
        case .codex:
            guard let id = event.turn_id, !id.isEmpty else { return }
            turn = id
        case .claude:
            turn = event.turn_id.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        }
        info["id"] = "\(event.session_id):\(turn)"
        if let project = projectName(fromWorkingDirectory: event.cwd) { info["project"] = project }
        DistributedNotificationCenter.default().postNotificationName(
            agentEvent, object: nil, userInfo: info, deliverImmediately: true
        )
    }
}

/// The notice on show, and the ones waiting behind it.
///
/// One notice shows at a time. Approvals come first, because an agent is blocked until someone
/// answers; a reply from another session waits instead of covering an approval that has not been
/// seen. A newer event from the same session replaces the older one, since only the session's
/// latest state still matters. Closing or reading the notice on show brings up the next one.
struct NotchNotices {
    private(set) var visible: NotchNotice?
    private(set) var unread: NotchNotice?
    private(set) var isReviewing = false
    /// Notices not yet seen, most important first.
    private(set) var waiting: [NotchNotice] = []
    private var completedIDs: [String] = []
    static let waitingLimit = 8

    /// The notice on show, read or not.
    var current: NotchNotice? { visible ?? unread }

    @discardableResult
    mutating func receive(_ notice: NotchNotice) -> Bool {
        guard !completedIDs.contains(notice.turnID), visible?.badgeID != notice.badgeID,
              unread?.badgeID != notice.badgeID, !waiting.contains(where: { $0.badgeID == notice.badgeID })
        else { return false }
        if notice.kind == .reply {
            completedIDs.append(notice.turnID)
            if completedIDs.count > 256 { completedIDs.removeFirst() }
        }
        waiting.removeAll { $0.sessionID == notice.sessionID }
        // A notice the person has opened is read, so a new one may take its place.
        if let current, !isReviewing, current.sessionID != notice.sessionID,
           current.kind == .approval, notice.kind == .reply {
            enqueue(notice)
            return true
        }
        if let current, !isReviewing, current.sessionID != notice.sessionID {
            enqueue(current)
        }
        visible = notice
        unread = nil
        isReviewing = false
        return true
    }

    mutating func expire() {
        if let visible, !isReviewing {
            unread = visible
            self.visible = nil
        } else {
            visible = nil
            isReviewing = false
            showNext()
        }
    }

    /// Drops notices that arrived at or before the cutoff.
    /// A notice the person has opened stays until they close it.
    mutating func forget(arrivedThrough cutoff: Date) {
        if let visible, !isReviewing, visible.date <= cutoff { self.visible = nil }
        if let unread, unread.date <= cutoff { self.unread = nil }
        waiting.removeAll { $0.date <= cutoff }
        if visible == nil && unread == nil { showNext() }
    }

    /// The arrival of the oldest notice that can still expire.
    var oldestForgettableDate: Date? {
        ([isReviewing ? nil : visible?.date, unread?.date] + waiting.map(\.date)).compactMap { $0 }.min()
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

    mutating func reopen() {
        guard visible == nil, let unread else { return }
        self.unread = nil
        visible = unread
        isReviewing = true
    }

    private mutating func showNext() {
        guard visible == nil, unread == nil, !waiting.isEmpty else { return }
        visible = waiting.removeFirst()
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
