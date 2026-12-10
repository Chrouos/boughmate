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
        precondition(notices.waiting == [first])
        notices.open()
        precondition(notices.visible == first && !notices.isReviewing && notices.waiting.isEmpty,
                     "closing a read notice brings up the one waiting behind it")
        notices.dismiss()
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
        var stale = NotchNotices()
        let old = NotchNotice(id: "s:2", source: .claude, date: .now.addingTimeInterval(-61))
        stale.receive(old)
        stale.expire()
        precondition(stale.oldestForgettableDate == old.date)
        stale.forget(arrivedThrough: .now.addingTimeInterval(-120))
        precondition(stale.unread == old)
        stale.forget(arrivedThrough: old.date)
        precondition(stale.unread == nil && stale.oldestForgettableDate == nil)
        stale.receive(NotchNotice(id: "s:3", source: .claude, date: .now.addingTimeInterval(-61)))
        stale.open()
        stale.forget(arrivedThrough: .now.addingTimeInterval(-60))
        precondition(stale.visible != nil && stale.isReviewing && stale.oldestForgettableDate == nil)

        // An approval from one session is not covered by a reply from another.
        var queue = NotchNotices()
        let blocked = NotchNotice(id: "a:1", source: .codex, date: .now.addingTimeInterval(-5), kind: .approval,
                                  project: "api")
        let finished = NotchNotice(id: "b:1", source: .claude, date: .now, project: "web")
        precondition(queue.receive(blocked) && queue.receive(finished))
        precondition(queue.visible == blocked && queue.waiting == [finished])
        queue.expire()
        precondition(queue.unread == blocked && queue.waiting == [finished], "the approval stays the unread notice")
        let laterApproval = NotchNotice(id: "c:1", source: .codex, date: .now, kind: .approval)
        precondition(queue.receive(laterApproval) && queue.visible == laterApproval && queue.unread == nil)
        precondition(queue.waiting == [blocked, finished], "waiting approvals come before replies")
        // A later event from the same session replaces its earlier one, shown or waiting.
        let resolved = NotchNotice(id: "a:2", source: .codex, date: .now)
        precondition(queue.receive(resolved) && queue.waiting == [resolved, finished].sorted { $0.date > $1.date })
        queue.dismiss()
        precondition(queue.visible == resolved && queue.waiting == [finished], "dismissing shows the next notice")
        queue.forget(arrivedThrough: .now.addingTimeInterval(60))
        precondition(queue.current == nil && queue.waiting.isEmpty && queue.oldestForgettableDate == nil)
        var crowd = NotchNotices()
        for index in 0...NotchNotices.waitingLimit + 1 {
            crowd.receive(NotchNotice(id: "s\(index):1", source: .codex, date: .now.addingTimeInterval(Double(index))))
        }
        precondition(crowd.waiting.count == NotchNotices.waitingLimit, "the queue keeps a bounded number of notices")

        precondition(NotchNotice.projectName(fromWorkingDirectory: "/Users/me/Projects/boughmate/") == "boughmate")
        precondition(NotchNotice.projectName(fromWorkingDirectory: NSHomeDirectory()) == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "/") == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "relative/path") == nil)
        precondition(NotchNotice.projectName(fromWorkingDirectory: "/" + String(repeating: "x", count: 200))?.count ==
                     NotchNotice.projectNameLimit)
        print("Notification checks passed")
    }
}
