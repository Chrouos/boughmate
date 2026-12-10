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

    func title(in language: SettingsLanguage) -> String {
        language.format(kind == .reply ? "%@ 已回覆" : "%@ 等待批准", source.name)
    }

    var badgeID: String { source.rawValue + ":" + kind.rawValue + ":" + id }
    var turnID: String { source.rawValue + ":" + id }

    static let agentEvent = Notification.Name("local.boughmate.codex.completed")

    static func postCodexEvent(input: Data) { postEvent(from: .codex, input: input) }

    /// Codex identifies each turn; Claude Code only identifies the session, so each of its events is unique.
    static func postEvent(from source: Source, input: Data) {
        struct HookEvent: Decodable {
            let hook_event_name: String
            let session_id: String
            let turn_id: String?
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
        DistributedNotificationCenter.default().postNotificationName(
            agentEvent, object: nil, userInfo: info, deliverImmediately: true
        )
    }
}

struct NotchNotices {
    private(set) var visible: NotchNotice?
    private(set) var unread: NotchNotice?
    private(set) var isReviewing = false
    private var completedIDs: [String] = []

    @discardableResult
    mutating func receive(_ notice: NotchNotice) -> Bool {
        guard !completedIDs.contains(notice.turnID), visible?.badgeID != notice.badgeID,
              unread?.badgeID != notice.badgeID else { return false }
        if notice.kind == .reply {
            completedIDs.append(notice.turnID)
            if completedIDs.count > 256 { completedIDs.removeFirst() }
        }
        visible = notice
        unread = nil
        isReviewing = false
        return true
    }

    mutating func expire() {
        if let visible, !isReviewing { unread = visible }
        visible = nil
        isReviewing = false
    }

    /// Drops notices that arrived at or before the cutoff.
    /// A notice the person has opened stays until they close it.
    mutating func forget(arrivedThrough cutoff: Date) {
        if let visible, !isReviewing, visible.date <= cutoff { self.visible = nil }
        if let unread, unread.date <= cutoff { self.unread = nil }
    }

    /// The arrival of the oldest notice that can still expire.
    var oldestForgettableDate: Date? {
        [isReviewing ? nil : visible?.date, unread?.date].compactMap { $0 }.min()
    }

    mutating func dismiss() {
        visible = nil
        unread = nil
        isReviewing = false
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
}
