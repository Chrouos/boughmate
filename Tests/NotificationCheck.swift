import Foundation

@main
enum NotificationCheck {
    static func main() {
        let first = NotchNotice(id: "first", source: .codex, date: .now)
        let second = NotchNotice(id: "second", source: .codex, date: .now)
        var notices = NotchNotices()
        notices.receive(first)
        notices.receive(first)
        notices.receive(second)
        precondition(notices.visible == second && notices.unread == nil)
        precondition(!notices.receive(first))
        notices.expire()
        precondition(notices.visible == nil && notices.unread == second)
        notices.reopen()
        precondition(notices.visible == second && notices.unread == nil)
        notices.open()
        precondition(notices.visible == nil && notices.unread == nil)
        notices.receive(second)
        precondition(notices.visible == nil && notices.unread == nil)
        let approval = NotchNotice(id: second.id, source: .codex, date: .now, kind: .approval)
        var approvals = NotchNotices()
        precondition(approvals.receive(approval))
        approvals.expire()
        precondition(approvals.unread == approval)
        precondition(approvals.receive(second))
        precondition(approvals.unread == nil && approvals.visible == second)
        precondition(!approvals.receive(approval))
        let sameIDFromClaude = NotchNotice(id: second.id, source: .claude, date: .now)
        precondition(approvals.receive(sameIDFromClaude) && approvals.visible == sameIDFromClaude)
        var claude = NotchNotices()
        let claudeReply = NotchNotice(id: "s:1", source: .claude, date: .now)
        precondition(claude.receive(claudeReply) && claude.visible?.title(in: .traditionalChinese) == "Claude 已回覆" &&
                     claude.visible?.title(in: .english) == "Claude replied")
        claude.dismiss()
        precondition(claude.visible == nil && claude.unread == nil)
        print("Notification checks passed")
    }
}
