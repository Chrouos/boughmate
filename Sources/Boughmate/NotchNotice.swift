import Foundation

enum NoticeBadgeSize: String, CaseIterable {
    case small, regular, large

    var title: String {
        switch self {
        case .small: "小型"
        case .regular: "標準"
        case .large: "大型"
        }
    }

    var height: CGFloat {
        switch self {
        case .small: 18
        case .regular: 22
        case .large: 28
        }
    }
}

enum NoticeStyle: String, CaseIterable {
    case glass, fade, still

    var title: String {
        switch self {
        case .glass: "玻璃反光"
        case .fade: "柔和淡入"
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

    var title: String {
        switch kind {
        case .reply: "\(source.name) 已回覆"
        case .approval: "\(source.name) 等待批准"
        }
    }

    var badgeID: String { source.rawValue + ":" + kind.rawValue + ":" + id }
    var turnID: String { source.rawValue + ":" + id }

    static let agentEvent = Notification.Name("local.boughmate.codex.completed")

    static func postCodexEvent(input: Data) { postEvent(from: .codex, input: input) }

    /// Codex identifies each turn; Claude Code only identifies the session, so each of its events is unique.
    static func postEvent(from source: Source, input: Data) {
        struct HookEvent: Decodable {
            let hook_event_name: Kind
            let session_id: String
            let turn_id: String?
        }
        guard let event = try? JSONDecoder().decode(HookEvent.self, from: input), !event.session_id.isEmpty else { return }
        let turn: String
        switch source {
        case .codex:
            guard let id = event.turn_id, !id.isEmpty else { return }
            turn = id
        case .claude:
            turn = event.turn_id.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        }
        DistributedNotificationCenter.default().postNotificationName(
            agentEvent, object: nil,
            userInfo: ["id": "\(event.session_id):\(turn)", "kind": event.hook_event_name.rawValue,
                       "source": source.rawValue],
            deliverImmediately: true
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
