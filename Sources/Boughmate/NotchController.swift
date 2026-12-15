import AppKit
import Carbon.HIToolbox
import SwiftUI

enum NotchTrigger: String, CaseIterable {
    case click
    case hover

    var title: String {
        switch self {
        case .click: "點擊"
        case .hover: "滑鼠停留"
        }
    }
}

enum NotchMotion: String {
    case standard
    case smooth
    case off

    func duration(expanding: Bool) -> TimeInterval {
        switch self {
        case .standard: expanding ? 0.25 : 0.19
        case .smooth: expanding ? 0.29 : 0.24
        case .off: 0
        }
    }
}

struct DisplayOption: Identifiable {
    let id: String
    let name: String
}

enum LyricTransition: String, CaseIterable {
    case rise, fade, off

    var title: String {
        switch self {
        case .rise: "上滑"
        case .fade: "淡入淡出"
        case .off: "關閉"
        }
    }
}

enum PlaybackTheme: String, CaseIterable {
    case mint, blue, rose, amber, graphite

    var title: String {
        switch self {
        case .mint: "薄荷綠"
        case .blue: "霧藍"
        case .rose: "玫瑰"
        case .amber: "琥珀"
        case .graphite: "石墨灰"
        }
    }

    var accent: Color {
        switch self {
        case .mint: Color(red: 0.65, green: 0.88, blue: 0.78)
        case .blue: Color(red: 0.62, green: 0.78, blue: 0.99)
        case .rose: Color(red: 0.99, green: 0.67, blue: 0.75)
        case .amber: Color(red: 0.98, green: 0.79, blue: 0.51)
        case .graphite: Color(red: 0.79, green: 0.81, blue: 0.84)
        }
    }

}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case general, notch, music, status, aiUsage, calendar, pet, notifications

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "一般"
        case .notch: "瀏海"
        case .music: "音樂"
        case .status: NotchTab.status.title
        case .aiUsage: NotchTab.aiUsage.title
        case .calendar: NotchTab.calendar.title
        case .pet: "寵物"
        case .notifications: "通知"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .notch: "rectangle.topthird.inset.filled"
        case .music: "music.note"
        case .status: "waveform.path"
        case .aiUsage: "chart.bar.xaxis"
        case .calendar: "calendar"
        case .pet: "pawprint"
        case .notifications: "bell"
        }
    }
}

/// The raw values are saved with the pinned tabs, so they stay as they were when the names changed.
enum NotchTab: String, CaseIterable {
    case home = "首頁"
    case music = "音樂"
    case status = "Status"
    case aiUsage = "AI Usage"
    case timer = "計時器"
    case calendar = "行事曆"
    case keepAwake = "保持喚醒"
    case appManager = "App 總管"

    static let defaultPinnedApps: [Self] = [.music, .status]
    static let apps: [Self] = defaultPinnedApps + [.aiUsage, .timer, .calendar, .keepAwake]

    var icon: String {
        switch self {
        case .home: "house"
        case .music: "music.note"
        case .status: "waveform.path"
        case .aiUsage: "chart.bar.xaxis"
        case .timer: "timer"
        case .calendar: "calendar"
        case .keepAwake: "cup.and.saucer"
        case .appManager: "square.grid.2x2"
        }
    }

    /// The name shown on the tab, in the App manager and in Settings, before translation.
    var title: String {
        switch self {
        case .status: "系統狀態"
        case .aiUsage: "AI 額度"
        default: rawValue
        }
    }
}

enum CompactContent: String, CaseIterable {
    case automatic, music, status, aiUsage, none

    var title: String {
        switch self {
        case .automatic: "自動"
        case .music: "音樂"
        case .status: "狀態"
        case .aiUsage: "AI 額度"
        case .none: "無"
        }
    }
}

enum CompactMusicPreview: String, CaseIterable {
    case title, lyrics

    var title: String {
        switch self {
        case .title: "曲名"
        case .lyrics: "歌詞（找不到時顯示曲名）"
        }
    }
}

enum CompactLyricsPlacement: String, CaseIterable {
    case inNotch, belowNotch

    var title: String {
        switch self {
        case .inNotch: "瀏海內"
        case .belowNotch: "瀏海下方"
        }
    }
}

enum CompactStatusMetric: String, CaseIterable, Identifiable {
    case cpu, memory, battery, thermal, disk, network, codex, claude

    var id: Self { self }

    /// Read from SystemStatus; the AI quotas come from Codex and Claude Code instead.
    var isSystem: Bool { self != .codex && self != .claude }

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "記憶體"
        case .battery: "電池"
        case .thermal: "散熱"
        case .disk: "磁碟"
        case .network: "網路"
        case .codex: "Codex"
        case .claude: "Claude"
        }
    }

    var icon: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.50percent"
        case .thermal: "thermometer.medium"
        case .disk: "internaldrive"
        case .network: "network"
        case .codex: "terminal"
        case .claude: "asterisk"
        }
    }
}

@MainActor
final class NotchController: NSObject, NSApplicationDelegate, ObservableObject {
    static let widthRange = -20.0...220.0
    static let thicknessRange = 12.0...72.0
    static let hoverDelayRange = 0.1...0.8
    static let compactTextHeight: CGFloat = 34
    static let compactMusicSideWidth: CGFloat = 120
    static let minimumCompactMusicSideWidth: CGFloat = 100
    static let defaultCompactStatusHeight: CGFloat = 30
    static let compactStatusHeightRange: ClosedRange<CGFloat> = 16...88
    private static let compactStatusIconsOnlyKey = "notch.compactStatusIconsOnly"
    private static let compactContentKey = "notch.compactContent"
    private static let compactMusicPreviewKey = "notch.compactMusicPreview"
    private static let compactLyricsPlacementKey = "notch.compactLyricsPlacement"
    private static let compactStatusWidthOffsetKey = "notch.compactStatusWidthOffset"
    private static let compactStatusHeightKey = "notch.compactStatusHeight"
    static let compactDiscSize: CGFloat = 22
    static let compactDiscBackgroundSize: CGFloat = 28
    static let compactDiscGap: CGFloat = 7
    private static let compactStatusMetricsKey = "notch.compactStatusMetrics"
    private static let lyricsPreferenceKey = "notch.systemLyricsEnabled"
    private static let pinnedAppsKey = "notch.pinnedApps"
    private static let homeLayoutKey = "notch.homeLayout"

    @Published private(set) var isExpanded = false
    @Published private(set) var isResizingForToggle = false
    @Published private(set) var shapeSize = CGSize(width: 148, height: 28)
    @Published private(set) var cameraInset: CGFloat = 0
    @Published private(set) var cameraWidth: CGFloat = 0
    @Published private(set) var collapsedWidth: CGFloat = 148
    @Published private(set) var displayOptions: [DisplayOption] = []
    @Published private(set) var activeDisplayName: String?
    @Published var settingsCategory: SettingsCategory? = .general
    @Published var settingsLanguage: SettingsLanguage {
        didSet {
            guard settingsLanguage != oldValue else { return }
            defaults.set(settingsLanguage.rawValue, forKey: "notch.settingsLanguage")
            settingsWindow?.title = settingsLanguage.text("Boughmate 設定")
            if let statusItem { updateStatusMenu(for: statusItem) }
            updateDisplayOptions()
        }
    }
    var shouldRevealStatusSizeInSettings = false
    @Published private(set) var notices = NotchNotices()
    static let noticeGap: CGFloat = 7
    var expandedNoticeRowHeight: CGFloat { max(34, noticeSize) }
    static let noticeDisplayDuration: TimeInterval = 8
    /// After this long the pet lets go of a notice, read or not.
    static let noticeLifetime: TimeInterval = 60
    @Published private(set) var noticeWidth: CGFloat = 0
    @Published private(set) var petWidth: CGFloat = 0
    @Published private(set) var petDiameter: CGFloat = 0
    @Published private(set) var petBottomSpace: CGFloat = 0
    /// The pet fills the collapsed bar's row, so it follows the bar's thickness instead of a
    /// separate size setting. Thin bars keep a recognisable minimum; thick ones stop at the maximum.
    static let petSizeRange: ClosedRange<CGFloat> = 24...60
    /// The expanded panel has room to spare beside it, so the pet grows to half the panel's body,
    /// up to this size, and shrinks back when the panel collapses.
    static let expandedPetMaximum: CGFloat = 96
    /// The left record and the right pet grow with the bar up to this size.
    static let compactSideMaximum: CGFloat = 60
    @Published var petEnabled: Bool {
        didSet {
            defaults.set(petEnabled, forKey: "pet.enabled")
            positionPanel()
            scheduleNoticeTimeout()
        }
    }
    @Published var selectedPetID: String {
        didSet { defaults.set(selectedPetID, forKey: "pet.species") }
    }
    @Published private(set) var petCatalog = NotchPetCatalog.load()
    /// The pet a new install starts with, whatever other pets sort ahead of it.
    static let defaultPetID = "snowSparrow"
    var selectedPet: NotchPetDefinition? {
        petCatalog.pets.first { $0.id == selectedPetID }
            ?? petCatalog.pets.first { $0.id == Self.defaultPetID }
            ?? petCatalog.pets.first
    }

    /// When Settings last reloaded the pets, so the button visibly confirms it ran.
    @Published private(set) var petsReloadedAt: Date?

    func reloadPets(from directory: URL = NotchPetCatalog.userDirectory) {
        petCatalog = NotchPetCatalog.load(userDirectory: directory)
        petsReloadedAt = .now
        positionPanel()
    }

    /// Adds a pet from a file the person picked or dropped, and shows it straight away.
    @discardableResult
    func installPet(from file: URL, into directory: URL = NotchPetCatalog.userDirectory) throws -> NotchPetDefinition {
        let pet = try NotchPetCatalog.install(file, into: directory)
        reloadPets(from: directory)
        selectedPetID = pet.id
        petEnabled = true
        return pet
    }
    /// Agents' notices arrive without a sound or a banner while a meeting with a link is under
    /// way, since a shared screen shows the banner and the project name to everyone.
    @Published var quietInMeetings: Bool {
        didSet { defaults.set(quietInMeetings, forKey: "notifications.quietInMeetings") }
    }

    /// A calendar event with a meeting link is in progress. Uses the events meeting reminders
    /// already loaded, so nothing more is read; without reminders this is never true.
    func isInMeeting(at now: Date = .now) -> Bool {
        meetingReminderEnabled && calendarModel.access == .granted &&
            calendarModel.agenda.timed.contains { $0.meeting != nil && $0.isInProgress(at: now) }
    }

    @Published var automaticNoticeBanner: Bool {
        didSet {
            defaults.set(automaticNoticeBanner, forKey: "notifications.automaticBanner")
            refreshNotice()
        }
    }
    /// Sessions with a turn under way, by "source:session". A session whose end event never
    /// arrives (the agent was killed, or no Interrupt hook is registered) is dropped
    /// `agentSessionTimeout` after its turn started so the pet can rest.
    @Published private(set) var agentSessions: [String: AgentSession] = [:] {
        didSet {
            // The AI usage page lists the sessions, so its height follows their number.
            if oldValue.count != agentSessions.count, isExpanded, selectedTab == .aiUsage { positionPanel() }
            // The circle beside the collapsed bar appears with the first session and leaves with the last.
            if oldValue.isEmpty != agentSessions.isEmpty, compactAgentsEnabled, !isExpanded { updatePanelSize() }
        }
    }
    /// Shows a circle left of the collapsed bar while an agent is at work.
    @Published var compactAgentsEnabled: Bool {
        didSet {
            guard compactAgentsEnabled != oldValue else { return }
            defaults.set(compactAgentsEnabled, forKey: "notifications.compactAgents")
            updatePanelSize()
        }
    }
    var activeAgentSessions: Set<String> { Set(agentSessions.keys) }
    private var agentSessionExpiry: Task<Void, Never>?
    static let agentSessionTimeout: TimeInterval = 3 * 60 * 60
    /// The collapsed notch opens the detail banner only when the notification is selected.
    static let noticeSizeRange: ClosedRange<CGFloat> = 20...60
    static let defaultNoticeSize: CGFloat = 24
    var noticeBannerHeight: CGFloat { noticeSize + 10 }
    static let noticeBannerGap: CGFloat = 6
    static let baseNoticeBannerWidth: CGFloat = 290
    /// The banner's contents grow with the size setting, so a larger banner is larger text and
    /// icons rather than the same contents in a taller capsule. 1 at the default size.
    var noticeBannerScale: CGFloat { noticeBannerHeight / (Self.defaultNoticeSize + 10) }
    var noticeBannerWidth: CGFloat { Self.baseNoticeBannerWidth * noticeBannerScale }
    @Published private(set) var noticeBannerSpace: CGFloat = 0
    @Published private(set) var noticeBannerInset: CGFloat = 0
    /// The approval card: the request's details and its buttons, a few lines tall.
    var approvalCardScale: CGFloat { min(noticeBannerScale, 1.4) }
    var approvalCardHeight: CGFloat { 100 * approvalCardScale }
    var approvalCardWidth: CGFloat { 340 * approvalCardScale }
    @Published var codexNoticesEnabled: Bool {
        didSet { defaults.set(codexNoticesEnabled, forKey: "notifications.codex") }
    }
    @Published var claudeNoticesEnabled: Bool {
        didSet { defaults.set(claudeNoticesEnabled, forKey: "notifications.claude") }
    }
    @Published var noticeSize: CGFloat {
        didSet {
            defaults.set(Double(noticeSize), forKey: "notifications.size")
            if noticeWidth > 0 || noticeBannerSpace > 0 { positionPanel() }
        }
    }
    @Published var noticeStyle: NoticeStyle {
        didSet { defaults.set(noticeStyle.rawValue, forKey: "notifications.style") }
    }
    /// The chosen sound for each event, observed by Settings on its own.
    let sounds: AlertSoundPlayer
    @Published private(set) var lastCodexEventDates: [NotchNotice.Kind: Date] = [:]
    /// When each source last sent any hook event, kept across launches so Settings can show
    /// whether a source's hooks are connected at all.
    @Published private(set) var lastAgentEventDates: [NotchNotice.Source: Date] = [:]
    /// When Boughmate last rewrote each source's hooks. Codex runs a changed hook only after
    /// someone trusts it, so until an event arrives after this, Settings says how.
    @Published private(set) var hooksWrittenDates: [NotchNotice.Source: Date] = [:]

    static func noteHooksWritten(for source: NotchNotice.Source, in defaults: UserDefaults, at date: Date = .now) {
        defaults.set(date.timeIntervalSince1970, forKey: "notifications.hooksWritten." + source.rawValue)
    }

    func noteHooksWritten(for source: NotchNotice.Source) {
        Self.noteHooksWritten(for: source, in: defaults)
        hooksWrittenDates[source] = .now
    }

    // MARK: Approvals

    /// An agent's approval request can be answered from the notch.
    @Published var approvesInNotch: Bool {
        didSet {
            defaults.set(approvesInNotch, forKey: "notifications.approveInNotch")
            if !approvesInNotch { pendingApprovals.keys.forEach(passPendingApproval) }
        }
    }
    /// Requests waiting for Allow or Deny, by "source:session".
    @Published private(set) var pendingApprovals: [String: PendingApproval] = [:]
    private var approvalServer: ApprovalServer?
    /// Read from the agent's settings on each request, which is rare enough to cost nothing.
    var approvalHookWaits: (NotchNotice.Source) -> Bool = { source in
        HookSetup.waitsForApproval(source: source, file: HookSetup.configURL(for: source))
    }

    /// The request behind the notice on show, when the notch can still answer it.
    var visiblePendingApproval: PendingApproval? {
        guard let notice = notices.visible, notice.kind == .approval else { return nil }
        return pendingApprovals[notice.sessionID]
    }

    private func startApprovalServer() {
        approvalServer = ApprovalServer()
        approvalServer?.onRequest = { [weak self] in self?.receiveApproval($0) }
        approvalServer?.onClose = { [weak self] in self?.approvalHookLeft(connection: $0, answered: $1) }
    }

    /// Shows the request as news first, then keeps the hook waiting only when someone can answer:
    /// the feature is on, the source's notices are on, no meeting is under way, and the agent's
    /// settings make it wait for the answer.
    func receiveApproval(_ incoming: ApprovalServer.Incoming) {
        handleAgentEvent(incoming.info)
        guard let source = incoming.info["source"].flatMap(NotchNotice.Source.init(rawValue:)),
              let session = incoming.info["session"] else {
            approvalServer?.reply(incoming.connection, .pass)
            return
        }
        let key = source.rawValue + ":" + session
        let enabled = source == .codex ? codexNoticesEnabled : claudeNoticesEnabled
        let shown = notices.current?.sessionID == key || notices.waiting.contains { $0.sessionID == key }
        guard approvesInNotch, enabled, shown, !(quietInMeetings && isInMeeting()), approvalHookWaits(source) else {
            approvalServer?.reply(incoming.connection, .pass)
            return
        }
        passPendingApproval(session: key)
        pendingApprovals[key] = PendingApproval(connection: incoming.connection, request: incoming.request,
                                                deadline: .now.addingTimeInterval(incoming.wait),
                                                handsOver: source == .codex)
        refreshNotice()
    }

    /// Allow or Deny from the card. The agent goes on, so the notice goes.
    func answerApproval(_ notice: NotchNotice, allow: Bool) {
        guard let pending = pendingApprovals.removeValue(forKey: notice.sessionID) else { return }
        approvalServer?.reply(pending.connection, allow ? .allow : .deny)
        settleAnsweredApproval(session: notice.sessionID)
    }

    /// The card's buttons. A click aimed at what was under the pointer before the card dropped in
    /// must not answer it, so clicks in its first moments are ignored.
    func answerApprovalFromCard(_ notice: NotchNotice, allow: Bool) {
        guard let pending = pendingApprovals[notice.sessionID], let shown = approvalCardShown,
              shown.connection == pending.connection,
              Date.now.timeIntervalSince(shown.date) >= Self.approvalClickDelay else { return }
        answerApproval(notice, allow: allow)
    }

    /// Long enough for the card to finish dropping in, short enough not to be noticed.
    static let approvalClickDelay: TimeInterval = 0.6
    /// The request on the card and when it came on screen.
    private var approvalCardShown: (connection: Int, date: Date)?

    /// Leaves the request to the agent's own window and goes there.
    func answerApprovalInAgent(_ notice: NotchNotice) {
        passPendingApproval(session: notice.sessionID)
        if !switchToAgent(appID: notice.appID, dismissing: notice) { dismissNotice() }
    }

    private func settleAnsweredApproval(session key: String) {
        if var session = agentSessions[key] {
            session.state = .working
            session.lastEvent = .now
            agentSessions[key] = session
        }
        cancelNoticeExit()
        notices.settleApproval(session: key)
        refreshNotice()
    }

    /// The hook left: answered in the agent, out of time, or the agent stopped it.
    private func approvalHookLeft(connection: Int, answered: Bool) {
        guard let key = pendingApprovals.first(where: { $0.value.connection == connection })?.key else { return }
        pendingApprovals[key] = nil
        if answered {
            settleAnsweredApproval(session: key)
        } else {
            refreshNotice()
        }
    }

    /// A request whose notice was closed or pushed out has no card left to answer it.
    private func passUnshownApprovals() {
        let shown = Set(([notices.visible, notices.unread] + notices.waiting).compactMap { $0?.sessionID })
        pendingApprovals.keys.filter { !shown.contains($0) }.forEach(passPendingApproval)
    }

    private func passPendingApproval(session key: String) {
        guard let pending = pendingApprovals.removeValue(forKey: key) else { return }
        approvalServer?.reply(pending.connection, .pass)
    }
    @Published private(set) var codexUsage = CodexUsage.State.idle
    @Published private(set) var isRefreshingCodexUsage = false
    var codexSnapshot: CodexUsage.Snapshot? {
        if case .loaded(let snapshot) = codexUsage { return snapshot }
        return nil
    }
    @Published private(set) var codexUsageUpdatedAt: Date? {
        // A new reading can add or drop a pace line, which changes the AI usage page's height.
        didSet {
            if isExpanded, selectedTab == .aiUsage { positionPanel() }
            scheduleQuotaResets()
        }
    }
    /// The latest refresh failed while an earlier reading is still shown; the reading stays so a
    /// brief outage does not blank the gauges.
    @Published private(set) var codexUsageRefreshFailed = false
    @Published var codexRefreshMinutes: Int {
        didSet { defaults.set(codexRefreshMinutes, forKey: "codex.usage.refreshMinutes") }
    }
    private var lastCodexUsageAttempt: ContinuousClock.Instant?
    private var noticeTimeout: Task<Void, Never>?
    private var noticeLifetimeTask: Task<Void, Never>?
    private var noticeExitTask: Task<Void, Never>?
    @Published private(set) var closingNotice: NotchNotice?

    var showsCompletionNotice: Bool {
        notices.visible.map { $0.kind != .approval } == true && !notices.isReviewing
    }

    var noticeExitDuration: TimeInterval {
        guard motion != .off, noticeStyle != .still else { return 0 }
        return (noticeStyle == .fade || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            ? 0.12 : motion.duration(expanding: false)
    }

    private var noticeExitRetention: TimeInterval {
        noticeExitDuration > 0 ? noticeExitDuration + 0.02 : 0
    }

    func testNotice(kind: NotchNotice.Kind = .reply, source: NotchNotice.Source = .codex, project: String? = nil) {
        receiveNotice(id: UUID().uuidString, kind: kind, source: source, project: project)
    }

    /// Shows a sample notice as an open banner, so the chosen style plays even while the pet carries mail.
    func previewNotice() {
        testNotice(kind: Bool.random() ? .approval : .reply, source: NotchNotice.Source.allCases.randomElement() ?? .codex,
                   project: "Boughmate")
        if !notices.isReviewing { openNotice() }
    }

    /// Clicking the banner reads the notice and puts it away without leaving an unread badge.
    func dismissNotice() {
        cancelNoticeExit()
        notices.dismiss()
        refreshNotice()
    }

    /// Brings forward the app the agent runs in and puts the notice away, since what is left
    /// to do happens there. Returns false when the app is no longer open.
    @discardableResult
    func switchToAgent(appID: String?, dismissing notice: NotchNotice? = nil) -> Bool {
        guard let app = AgentApp.running(appID) else { return false }
        if let notice, notices.current?.badgeID == notice.badgeID { dismissNotice() }
        if isExpanded { toggle() }
        return app.activate()
    }

    func refreshCodexUsage() async {
        guard !isRefreshingCodexUsage, !Task.isCancelled else { return }
        isRefreshingCodexUsage = true
        defer { isRefreshingCodexUsage = false }
        do {
            let snapshot = try await CodexUsage.read()
            try Task.checkCancellation()
            codexUsage = .loaded(snapshot)
            codexUsageUpdatedAt = .now
            codexUsageRefreshFailed = false
        } catch CodexUsage.Failure.executableNotFound {
            guard !Task.isCancelled else { return }
            codexUsage = .executableNotFound
            codexUsageRefreshFailed = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            if codexSnapshot == nil {
                codexUsage = .unavailable
            } else {
                codexUsageRefreshFailed = true
            }
        }
        lastCodexUsageAttempt = .now
    }

    func monitorCodexUsage() async {
        let interval = Duration.seconds(codexRefreshMinutes * 60)
        while !Task.isCancelled {
            do {
                if let lastCodexUsageAttempt, lastCodexUsageAttempt + interval > .now {
                    try await Task.sleep(until: lastCodexUsageAttempt + interval, clock: .continuous)
                } else if isRefreshingCodexUsage {
                    try await Task.sleep(for: .seconds(1))
                } else {
                    await refreshCodexUsage()
                }
            } catch { return }
        }
    }

    func openNotice() {
        if notices.isReviewing {
            closeNoticeSummary()
            return
        }
        notices.open()
        refreshNotice()
    }

    private func receiveNotice(id: String, kind: NotchNotice.Kind, source: NotchNotice.Source, project: String? = nil,
                               appID: String? = nil) {
        var updated = notices
        let quiet = quietInMeetings && isInMeeting()
        let notice = NotchNotice(id: id, source: source, date: .now, kind: kind, project: project, appID: appID,
                                 isQuiet: quiet)
        guard updated.receive(notice) else { return }
        if !quiet { sounds.play(kind == .approval ? .approval : .reply) }
        let changedVisibleNotice = notices.visible != updated.visible
        cancelNoticeExit()
        notices = updated
        if changedVisibleNotice { refreshNotice() } else { scheduleNoticeLifetime() }
    }

    /// Drops sessions that outlived the timeout, then waits for the next one to expire.
    func expireAgentSessions(now: Date = .now) {
        let expired = agentSessions.values.filter { now.timeIntervalSince($0.started) >= Self.agentSessionTimeout }.map(\.id)
        guard !expired.isEmpty else { return }
        for key in expired {
            agentSessions[key] = nil
            passPendingApproval(session: key)
        }
        if expired.reduce(false, { notices.settleApproval(session: $1) || $0 }) { refreshNotice() }
    }

    private func scheduleAgentSessionExpiry() {
        agentSessionExpiry?.cancel()
        agentSessionExpiry = nil
        guard let oldest = agentSessions.values.map(\.started).min() else { return }
        let delay = max(1, oldest.addingTimeInterval(Self.agentSessionTimeout).timeIntervalSinceNow)
        agentSessionExpiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.expireAgentSessions()
            self.scheduleAgentSessionExpiry()
        }
    }

    // MARK: Claude Code usage

    /// The last limits Claude Code reported, shared by AI Usage and the Home card.
    @Published private(set) var claudeUsage: ClaudeUsage.Snapshot? {
        didSet {
            if isExpanded, selectedTab == .aiUsage { positionPanel() }
            scheduleQuotaResets()
        }
    }

    // MARK: Quota resets

    /// A window this full when last read gets a notice the moment it resets; resets of quotas
    /// with room to spare pass quietly.
    static let quotaResetThreshold: Double = 90
    /// The resets waiting to be announced, by notice id.
    private(set) var armedQuotaResets: [String: (source: NotchNotice.Source, title: String, resetsAt: Date)] = [:]
    private var announcedQuotaResets: Set<String> = []
    private var quotaResetTask: Task<Void, Never>?

    /// Arms a notice for every nearly spent window from the latest readings and sleeps until the
    /// first reset. Nothing is read meanwhile; a new reading re-arms.
    func scheduleQuotaResets(now: Date = .now) {
        quotaResetTask?.cancel()
        quotaResetTask = nil
        let format = CodexUsageFormat(language: settingsLanguage)
        var armed: [String: (source: NotchNotice.Source, title: String, resetsAt: Date)] = [:]
        let readings: [(NotchNotice.Source, [AIUsageWindow])] = [(.codex, codexSnapshot?.windows ?? []),
                                                                  (.claude, claudeUsage?.windows ?? [])]
        for (source, windows) in readings {
            for window in windows where window.usedPercent >= Self.quotaResetThreshold {
                guard let seconds = window.resetsAt, seconds > now.timeIntervalSince1970 else { continue }
                let id = "quota-\(source.rawValue)-\(window.windowDurationMins ?? 0)-\(Int(seconds)):reset"
                guard !announcedQuotaResets.contains(id) else { continue }
                armed[id] = (source, format.shortTitle(window), Date(timeIntervalSince1970: seconds))
            }
        }
        armedQuotaResets = armed
        guard let first = armed.values.map(\.resetsAt).min() else { return }
        quotaResetTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, first.timeIntervalSince(now)))) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.announceQuotaResets()
            self.scheduleQuotaResets()
        }
    }

    /// Posts a notice for each armed window whose reset time has come.
    func announceQuotaResets(now: Date = .now) {
        for (id, reset) in armedQuotaResets.sorted(by: { $0.value.resetsAt < $1.value.resetsAt })
            where reset.resetsAt <= now && !announcedQuotaResets.contains(id) {
            announcedQuotaResets.insert(id)
            armedQuotaResets[id] = nil
            receiveNotice(id: id, kind: .quotaReset, source: reset.source, project: reset.title)
        }
    }

    /// Where the status line command saves Claude Code's limits; the screenshots read a sample instead.
    var claudeUsageFile = ClaudeUsage.file

    func reloadClaudeUsage() {
        claudeUsage = try? ClaudeUsage.load(from: claudeUsageFile)
    }

    @objc private func receiveClaudeUsage(_ notification: Notification) {
        reloadClaudeUsage()
    }

    /// Which services the Home AI usage card lists; one card covers every service so the gallery does not grow.
    @Published var homeShowsCodex: Bool {
        didSet { defaults.set(homeShowsCodex, forKey: "home.ai.codex") }
    }
    @Published var homeShowsClaude: Bool {
        didSet { defaults.set(homeShowsClaude, forKey: "home.ai.claude") }
    }
    /// Which service the Home AI card leads with when it fits only one reading.
    @Published var homeAIFocus: AIUsageFocus {
        didSet { defaults.set(homeAIFocus.rawValue, forKey: "home.ai.focus") }
    }

    /// When each service was last used: its last hook event, or for Claude Code also the last
    /// limits its status line saved. Codex's quota is polled, so its arrival says nothing about use.
    var aiLastUsed: [NotchNotice.Source: Date] {
        var dates = lastAgentEventDates
        if let saved = claudeUsage?.updatedAt { dates[.claude] = max(dates[.claude] ?? saved, saved) }
        return dates
    }

    @objc private func receiveCodexEvent(_ event: Notification) {
        var info: [String: String] = [:]
        for case let (key as String, value as String) in event.userInfo ?? [:] { info[key] = value }
        handleAgentEvent(info)
    }

    /// A hook event, arriving as news or with an approval request.
    private func handleAgentEvent(_ info: [String: String]) {
        guard let rawKind = info["kind"] else { return }
        let source = info["source"].flatMap(NotchNotice.Source.init(rawValue:)) ?? .codex
        lastAgentEventDates[source] = .now
        defaults.set(Date.now.timeIntervalSince1970, forKey: "notifications.lastEvent." + source.rawValue)
        let project = info["project"].flatMap { name in
            name.isEmpty || name.count > NotchNotice.projectNameLimit ? nil : name
        }
        let appID = info["app"].flatMap { AgentApp.isValid($0) ? $0 : nil }
        if let session = info["session"], !session.isEmpty, session.utf8.count <= 256 {
            let key = source.rawValue + ":" + session
            switch rawKind {
            case "UserPromptSubmit":
                agentSessions[key] = AgentSession(id: key, source: source, project: project, appID: appID,
                                                  state: .working, started: .now, lastEvent: .now)
                scheduleAgentSessionExpiry()
            case "PermissionRequest":
                // A turn that began before Boughmate opened is still under way.
                var asking = agentSessions[key] ?? AgentSession(id: key, source: source, project: project, appID: appID,
                                                                 state: .working, started: .now, lastEvent: .now)
                asking.state = .askedForApproval
                asking.lastEvent = .now
                asking.project = project ?? asking.project
                asking.appID = appID ?? asking.appID
                agentSessions[key] = asking
                scheduleAgentSessionExpiry()
            case "Stop", "Interrupt", "SessionEnd":
                agentSessions[key] = nil
                scheduleAgentSessionExpiry()
            default: break
            }
            // Any later event from the session means the approval was answered or is no longer needed.
            if rawKind != "PermissionRequest" {
                passPendingApproval(session: key)
                if notices.settleApproval(session: key) { refreshNotice() }
            }
        }
        guard let id = info["id"], !id.isEmpty, id.utf8.count <= 256,
              let kind = NotchNotice.Kind(hookEvent: rawKind) else { return }
        switch source {
        case .codex:
            lastCodexEventDates[kind] = .now
            guard codexNoticesEnabled else { return }
        case .claude:
            guard claudeNoticesEnabled else { return }
        }
        receiveNotice(id: id, kind: kind, source: source, project: project, appID: appID)
    }

    private func refreshNotice() {
        passUnshownApprovals()
        let wasTucked = isTucked
        updateAutoHide(pointer: NSEvent.mouseLocation)
        if wasTucked == isTucked { positionPanel() }
        scheduleNoticeTimeout()
        scheduleNoticeLifetime()
    }

    private func scheduleNoticeLifetime() {
        noticeLifetimeTask?.cancel()
        noticeLifetimeTask = nil
        guard let oldest = notices.oldestForgettableDate else { return }
        let delay = max(0, oldest.addingTimeInterval(Self.noticeLifetime).timeIntervalSinceNow)
        noticeLifetimeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.notices.forget(arrivedThrough: Date.now.addingTimeInterval(-Self.noticeLifetime))
            self.refreshNotice()
        }
    }

    private func scheduleNoticeTimeout() {
        noticeTimeout?.cancel()
        noticeTimeout = nil
        // A request the notch can still answer stays until it is answered or handed back.
        guard notices.visible != nil, visiblePendingApproval == nil,
              petWidth > 0 || noticeWidth > 0 || noticeBannerSpace > 0, !isResizingForToggle else { return }
        let duration = notices.isReviewing ? 2 - noticeExitRetention : Self.noticeDisplayDuration
        noticeTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            if self.notices.isReviewing {
                self.closeNoticeSummary()
            } else {
                self.notices.expire()
                self.refreshNotice()
            }
        }
    }

    private func closeNoticeSummary() {
        let retention = noticeExitRetention
        if retention > 0, noticeWidth > 0 || noticeBannerSpace > 0 {
            closingNotice = notices.visible
            noticeExitTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(retention)) } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.closingNotice = nil
                self.noticeExitTask = nil
                self.positionPanel()
            }
        }
        notices.expire()
        refreshNotice()
    }

    private func cancelNoticeExit() {
        noticeExitTask?.cancel()
        noticeExitTask = nil
        if closingNotice != nil { closingNotice = nil }
    }

    private var hasCompactTrack = false
    private var isCompactTrackPlaying = false

    var resolvedCompactContent: CompactContent {
        guard compactContent == .automatic else { return compactContent }
        return isCompactTrackPlaying ? .music : .status
    }

    var showsCompactDisc: Bool {
        compactDiscEnabled && (showsStatusSummary ? isCompactTrackPlaying : hasCompactTrack)
    }

    var compactDiscDiameter: CGFloat {
        switch resolvedCompactContent {
        // Like the pet on the right, the record fills the bar's row so both sides follow its thickness.
        case .status, .aiUsage:
            min(Self.compactSideMaximum, compactStatusBaseHeight)
        case .none:
            min(Self.compactSideMaximum, thickness)
        case .automatic, .music:
            Self.compactDiscBackgroundSize
        }
    }

    var compactDiscGap: CGFloat { max(4, min(Self.compactDiscGap, compactDiscDiameter / 4)) }

    /// The circles left of the bar: the record, a countdown beside it until it is dismissed, and
    /// outermost a meeting about to start.
    var compactDiscSpace: CGFloat {
        isExpanded ? 0 : CGFloat(compactLeadingCount) * (compactDiscDiameter + compactDiscGap)
    }

    var showsCompactTimer: Bool { countdown.timer.isActive }
    var showsCompactAgents: Bool { compactAgentsEnabled && !agentSessions.isEmpty }
    var showsCompactKeepAwake: Bool { keepAwake.isOn }
    var showsCompactMeeting: Bool { meetingReminder != nil }
    var showsCompactLeading: Bool { compactLeadingCount > 0 }
    private var compactLeadingCount: Int {
        (showsCompactKeepAwake ? 1 : 0) + (showsCompactMeeting ? 1 : 0) + (showsCompactAgents ? 1 : 0)
            + (showsCompactTimer ? 1 : 0)
            + (showsCompactDisc ? 1 : 0)
    }

    // MARK: Timer

    /// The countdown, observed by the views that show it.
    let countdown: TimerModel
    /// Keeps the Mac awake for a while, from the menu bar.
    let keepAwake = KeepAwake()

    /// The coming events, read once a calendar view appears, or at launch for the reminder.
    let calendarModel = CalendarModel()

    // MARK: Meeting reminder

    private static let meetingReminderKey = "calendar.meetingReminder"
    private static let remindedEventKey = "calendar.remindedEvent"
    private static let meetingReminderLeadKey = "calendar.meetingReminderLead"
    /// How long the banner under the bar stays before the badge beside it carries on alone.
    static let meetingBannerDuration: TimeInterval = 30

    @Published var meetingReminderEnabled: Bool {
        didSet {
            guard meetingReminderEnabled != oldValue else { return }
            defaults.set(meetingReminderEnabled, forKey: Self.meetingReminderKey)
            // Only an existing grant is used here; this never asks for access.
            if meetingReminderEnabled && CalendarModel.currentAccess() == .granted { calendarModel.activate() }
            updateMeetingReminder()
        }
    }
    /// Minutes before an event's start that the reminder comes, one of `MeetingReminder.leadChoices`.
    @Published var meetingReminderLead: Int {
        didSet {
            guard meetingReminderLead != oldValue else { return }
            defaults.set(meetingReminderLead, forKey: Self.meetingReminderLeadKey)
            updateMeetingReminder()
        }
    }
    /// The event shown beside the bar, from the lead before its start until five minutes after.
    @Published private(set) var meetingReminder: CalendarEvent?
    /// The event announced in the banner under the bar, for its first half minute.
    @Published private(set) var meetingBanner: CalendarEvent?
    private var meetingReminderTask: Task<Void, Never>?
    private var meetingBannerTask: Task<Void, Never>?

    /// Shows or drops the badge for the current moment, then sleeps until the next time it can
    /// change. The agenda reloading or the Mac waking calls this again.
    func updateMeetingReminder(now: Date = .now) {
        meetingReminderTask?.cancel()
        meetingReminderTask = nil
        let agenda = meetingReminderEnabled && calendarModel.access == .granted ? calendarModel.agenda : CalendarAgenda()
        let lead = TimeInterval(meetingReminderLead * 60)
        let event = MeetingReminder.event(in: agenda, at: now, lead: lead)
        if event != meetingReminder {
            let hadBadge = meetingReminder != nil
            let isNew = event != nil && event?.id != meetingReminder?.id
            meetingReminder = event
            // One chime and banner per event, kept across relaunches; one already under way stays quiet.
            if isNew, let event, MeetingReminder.alerts(event, at: now),
               defaults.string(forKey: Self.remindedEventKey) != event.id {
                defaults.set(event.id, forKey: Self.remindedEventKey)
                sounds.play(.meeting)
                showMeetingBanner(event)
            } else if hadBadge != (event != nil) && !isExpanded {
                updatePanelSize()
            }
        }
        // A banner whose event was moved, deleted or switched off goes with it; one whose details
        // changed shows them.
        if let banner = meetingBanner, banner.id != event?.id { dismissMeetingBanner() }
        else if meetingBanner != nil, meetingBanner != event { meetingBanner = event }
        guard let next = MeetingReminder.nextChange(in: agenda, after: now, lead: lead) else { return }
        meetingReminderTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(next.timeIntervalSinceNow), clock: .continuous) } catch { return }
            guard !Task.isCancelled else { return }
            self?.updateMeetingReminder()
        }
    }

    /// Clicking the meeting beside the bar opens the Calendar page.
    func showCalendar() {
        dismissMeetingBanner()
        open(.calendar)
    }

    /// Shows the banner under the collapsed bar, revealing a tucked bar, for half a minute.
    private func showMeetingBanner(_ event: CalendarEvent) {
        meetingBannerTask?.cancel()
        meetingBanner = event
        refreshMeetingBanner()
        meetingBannerTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Self.meetingBannerDuration)) } catch { return }
            self?.dismissMeetingBanner()
        }
    }

    /// Puts the banner away; the badge beside the bar stays until five minutes after the start.
    func dismissMeetingBanner() {
        meetingBannerTask?.cancel()
        meetingBannerTask = nil
        guard meetingBanner != nil else { return }
        meetingBanner = nil
        refreshMeetingBanner()
    }

    /// Joins from the banner, which then goes away.
    func joinMeetingFromBanner(_ meeting: MeetingLink) {
        calendarModel.join(meeting)
        dismissMeetingBanner()
    }

    private func refreshMeetingBanner() {
        let wasTucked = isTucked
        updateAutoHide(pointer: NSEvent.mouseLocation)
        if wasTucked == isTucked { positionPanel() }
    }

    /// Clicking the countdown beside the bar opens its page; a finished one is dismissed on the way.
    func showTimer() {
        // A finished focus stays, so the page offers the break or the next focus.
        if countdown.timer.state == .finished, countdown.timer.focus == nil { countdown.reset() }
        open(.timer)
    }

    /// Opens the panel on one page, as clicking the record or the countdown beside the bar does.
    func open(_ tab: NotchTab) {
        selectedTab = tab
        if !isExpanded {
            hoverTask?.cancel()
            setExpanded(true)
        }
    }

    private var showsCompactMusicText: Bool {
        hasCompactTrack && resolvedCompactContent == .music
    }

    var showsCompactMusicBesideCamera: Bool {
        showsCompactMusicText && cameraWidth > 0 &&
            collapsedWidth >= cameraWidth + 2 * Self.minimumCompactMusicSideWidth
    }

    @Published private(set) var compactStatusMetrics: [CompactStatusMetric]

    var compactAIReadings: CompactAIReadings {
        CompactAIReadings(codex: codexSnapshot?.windows ?? [], claude: claudeUsage?.windows ?? [])
    }

    /// When a Claude Code window resets, so the summary redraws then and drops the stale reading.
    var compactAIResetDates: [Date] {
        (claudeUsage?.windows ?? []).compactMap { $0.resetsAt.map(Date.init(timeIntervalSince1970:)) }
            .filter { $0 > .now }.sorted()
    }

    /// Codex is asked for its quota only while the collapsed summary shows it and someone can read it.
    var compactCodexRefreshInterval: Int? {
        displayedCompactMetrics.contains(.codex) && canReadPanel && !isTucked ? codexRefreshMinutes : nil
    }

    var hasStatusPreview: Bool { compactContent != .music && compactContent != .none }

    /// The status and AI quota summaries share one layout, sized by the same width and thickness.
    var showsStatusSummary: Bool { resolvedCompactContent == .status || resolvedCompactContent == .aiUsage }

    /// What the collapsed summary shows: the chosen Status metrics, or both AI quotas.
    var displayedCompactMetrics: [CompactStatusMetric] {
        compactContent == .aiUsage ? [.codex, .claude] : compactStatusMetrics
    }

    var configuredMusicPreviewWidth: CGFloat {
        let automaticWidth = cameraWidth > 0 ? cameraWidth + 2 * Self.compactMusicSideWidth : 220
        return min(availablePanelWidth, automaticWidth + widthAdjustment)
    }

    var compactStatusLayout: CompactStatusLayout {
        CompactStatusLayout(metrics: displayedCompactMetrics, cameraWidth: cameraWidth)
    }

    var compactStatusBaseHeight: CGFloat {
        compactStatusLayout.hasCamera ? cameraInset : compactStatusHeight
    }

    var compactStatusRevealHeight: CGFloat {
        compactStatusHeight + 2 * CompactStatusPreview.supplementalPadding
    }

    @Published private(set) var showsSupplementalStatus = false
    private var supplementalStatusMotion: TimeInterval {
        motion == .off || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
    }
    private var supplementalStatusClosingUntil: ContinuousClock.Instant?

    private var canShowSupplementalStatus: Bool {
        !isExpanded && !isTucked && showsStatusSummary &&
            cameraWidth > 0 && displayedCompactMetrics.count > 2
    }

    private var automaticStatusWidth: CGFloat { compactStatusLayout.automaticWidth }

    var compactStatusWidthRange: ClosedRange<CGFloat> { compactStatusWidthRange(for: compactStatusLayout) }

    func compactStatusWidthRange(for layout: CompactStatusLayout) -> ClosedRange<CGFloat> {
        let available = max(cameraWidth, availablePanelWidth - 2 * compactDiscSpace)
        let lower = min(available, layout.minimumWidth)
        return lower...max(lower, min(available, layout.automaticWidth + 220))
    }

    /// The summary width for a set of metrics with the user's width adjustment, so the Status
    /// page can preview its own metrics while the bar shows the AI quotas.
    func compactStatusWidth(for layout: CompactStatusLayout) -> CGFloat {
        let range = compactStatusWidthRange(for: layout)
        return min(range.upperBound, max(range.lowerBound, layout.automaticWidth + compactStatusWidthOffset))
    }

    var compactStatusWidth: CGFloat {
        get { compactStatusWidth(for: compactStatusLayout) }
        set {
            let range = compactStatusWidthRange
            compactStatusWidthOffset = min(range.upperBound, max(range.lowerBound, newValue)) - automaticStatusWidth
        }
    }

    @Published private var availablePanelWidth: CGFloat = 1000
    @Published private var compactStatusWidthOffset: CGFloat {
        didSet {
            guard compactStatusWidthOffset != oldValue else { return }
            defaults.set(compactStatusWidthOffset, forKey: Self.compactStatusWidthOffsetKey)
            if !isExpanded && showsStatusSummary { updatePanelSize() }
        }
    }

    var compactStatusHeightRange: ClosedRange<CGFloat> { Self.compactStatusHeightRange }

    var compactStatusHeight: CGFloat {
        get { statusHeightPreference }
        set {
            statusHeightPreference = min(compactStatusHeightRange.upperBound,
                                         max(compactStatusHeightRange.lowerBound, newValue))
        }
    }

    @Published private var statusHeightPreference: CGFloat {
        didSet {
            guard statusHeightPreference != oldValue else { return }
            defaults.set(statusHeightPreference, forKey: Self.compactStatusHeightKey)
            if !isExpanded && showsStatusSummary { updatePanelSize() }
        }
    }

    func resetCompactStatusSize() {
        compactStatusWidthOffset = 0
        statusHeightPreference = Self.defaultCompactStatusHeight
    }

    var compactStatusSizeIsDefault: Bool {
        compactStatusWidthOffset == 0 && statusHeightPreference == Self.defaultCompactStatusHeight
    }

    func setCompactStatusMetric(_ metric: CompactStatusMetric, enabled: Bool) {
        var ordered = compactStatusMetrics.filter { $0 != metric }
        if enabled {
            guard !compactStatusMetrics.contains(metric) else { return }
            ordered.append(metric)
        }
        saveCompactStatusMetrics(ordered)
    }

    @discardableResult
    func swapCompactStatusMetrics(_ source: CompactStatusMetric, _ target: CompactStatusMetric) -> Bool {
        guard source != target,
              let from = compactStatusMetrics.firstIndex(of: source),
              let to = compactStatusMetrics.firstIndex(of: target) else { return false }
        var ordered = compactStatusMetrics
        ordered.swapAt(from, to)
        saveCompactStatusMetrics(ordered)
        return true
    }

    private func saveCompactStatusMetrics(_ ordered: [CompactStatusMetric]) {
        guard !ordered.isEmpty, ordered != compactStatusMetrics else { return }
        compactStatusMetrics = ordered
        defaults.set(ordered.map(\.rawValue), forKey: Self.compactStatusMetricsKey)
        updatePanelObservation()
        if !isExpanded && showsStatusSummary { updatePanelSize() }
    }

    var showsCompactPlayback: Bool { showsCompactDisc || showsCompactMusicText }
    var showsCompactText: Bool { showsStatusSummary || showsCompactMusicText }

    private var observesCompactMusic: Bool {
        compactDiscEnabled || compactContent == .automatic || compactContent == .music
    }

    @Published var compactContent: CompactContent {
        didSet {
            guard compactContent != oldValue else { return }
            defaults.set(compactContent.rawValue, forKey: Self.compactContentKey)
            updatePanelObservation()
            updatePanelSize()
        }
    }
    @Published var compactMusicPreview: CompactMusicPreview {
        didSet {
            guard compactMusicPreview != oldValue else { return }
            defaults.set(compactMusicPreview.rawValue, forKey: Self.compactMusicPreviewKey)
        }
    }

    @Published var compactLyricsPlacement: CompactLyricsPlacement {
        didSet {
            guard compactLyricsPlacement != oldValue else { return }
            defaults.set(compactLyricsPlacement.rawValue, forKey: Self.compactLyricsPlacementKey)
            if !isResizingForToggle { positionPanel() }
        }
    }

    var showsLyricsBelowNotch: Bool {
        compactLyricsPlacement == .belowNotch && lyricsEnabled && !isExpanded &&
            !isTucked && !isResizingForToggle && isCompactTrackPlaying && lyrics.lyrics != nil
    }

    @Published var compactDiscEnabled: Bool {
        didSet {
            guard compactDiscEnabled != oldValue else { return }
            defaults.set(compactDiscEnabled, forKey: "notch.compactDiscEnabled")
            updatePanelObservation()
            updatePanelSize()
        }
    }
    @Published private(set) var pinnedApps: [NotchTab]
    @Published var isEditingHome = false {
        didSet {
            guard isEditingHome != oldValue else { return }
            if !isEditingHome {
                isShowingCardGallery = false
                homeLayout.removeLeadingEmptyRows()
                homeLayoutUndoStack.removeAll()
            }
            if isExpanded && selectedTab == .home { positionPanel() }
        }
    }
    @Published var isShowingCardGallery = false {
        didSet {
            guard isShowingCardGallery != oldValue, isExpanded, selectedTab == .home else { return }
            updatePanelObservation()
            positionPanel()
        }
    }
    /// Layouts from before each change made while editing Home, newest last, so Undo can step back.
    /// The history ends with the editing session.
    @Published private(set) var homeLayoutUndoStack: [HomeLayout] = []
    private static let homeLayoutUndoLimit = 30
    private var isUndoingHomeLayout = false

    func undoHomeLayoutChange() {
        guard let previous = homeLayoutUndoStack.popLast() else { return }
        isUndoingHomeLayout = true
        homeLayout = previous
        isUndoingHomeLayout = false
    }

    @Published var homeLayout: HomeLayout {
        didSet {
            guard homeLayout != oldValue else { return }
            if isEditingHome && !isUndoingHomeLayout {
                homeLayoutUndoStack.append(oldValue)
                if homeLayoutUndoStack.count > Self.homeLayoutUndoLimit { homeLayoutUndoStack.removeFirst() }
            }
            if let data = try? JSONEncoder().encode(homeLayout) {
                defaults.set(data, forKey: Self.homeLayoutKey)
            }
            updatePanelObservation()
            if isExpanded && selectedTab == .home { positionPanel() }
        }
    }
    @Published var selectedTab: NotchTab = .home {
        didSet {
            guard selectedTab != oldValue else { return }
            isEditingHome = false
            updatePanelObservation()
            if isExpanded && !isResizingForToggle {
                positionPanel(duration: tabTransitionDuration, timing: .easeInEaseOut)
            }
        }
    }
    var tabTransitionDuration: TimeInterval {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : motion.duration(expanding: false)
    }

    @Published var lyricsEnabled: Bool {
        didSet {
            guard lyricsEnabled != oldValue else { return }
            defaults.set(lyricsEnabled, forKey: Self.lyricsPreferenceKey)
            lyricsMenuItem?.state = lyricsEnabled ? .on : .off
            updatePanelObservation()
            if !isResizingForToggle && ((isExpanded && selectedTab == .music) || compactLyricsPlacement == .belowNotch) {
                positionPanel()
            }
        }
    }
    @Published var preferredDisplayID: String? {
        didSet {
            guard preferredDisplayID != oldValue else { return }
            defaults.set(preferredDisplayID, forKey: "notch.preferredDisplayID")
            displayID = nil
            updatePanelSize()
            updateFullScreenState()
        }
    }
    @Published var widthAdjustment: Double {
        didSet {
            defaults.set(widthAdjustment, forKey: "notch.widthAdjustment")
            updatePanelSize()
        }
    }
    @Published var thickness: Double {
        didSet {
            defaults.set(thickness, forKey: "notch.thickness")
            updatePanelSize()
        }
    }
    @Published var trigger: NotchTrigger {
        didSet {
            defaults.set(trigger.rawValue, forKey: "notch.trigger")
            hoverTask?.cancel()
        }
    }
    @Published var motion: NotchMotion {
        didSet { defaults.set(motion.rawValue, forKey: "notch.motion") }
    }
    @Published var lyricTransition: LyricTransition {
        didSet { defaults.set(lyricTransition.rawValue, forKey: "notch.lyricTransition") }
    }
    @Published var backgroundTheme: NotchBackgroundTheme {
        didSet {
            defaults.set(backgroundTheme.rawValue, forKey: "notch.backgroundTheme")
            if backgroundTheme != oldValue { peek() }
        }
    }
    @Published var playbackTheme: PlaybackTheme {
        didSet { defaults.set(playbackTheme.rawValue, forKey: "notch.playbackTheme") }
    }
    @Published var hoverDelay: Double {
        didSet {
            defaults.set(hoverDelay, forKey: "notch.hoverDelay")
            hoverTask?.cancel()
        }
    }
    /// Keeps the collapsed notch tucked against the top edge until the pointer reaches it.
    @Published var autoHide: Bool {
        didSet {
            guard autoHide != oldValue else { return }
            defaults.set(autoHide, forKey: Self.autoHideKey)
            updateRevealMonitors()
            updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        }
    }
    /// Tucks the notch away while a full-screen app or video covers its display, as auto-hide does.
    @Published var hidesInFullScreen: Bool {
        didSet {
            guard hidesInFullScreen != oldValue else { return }
            defaults.set(hidesInFullScreen, forKey: Self.hidesInFullScreenKey)
            updateFullScreenState()
        }
    }
    @Published private(set) var isFullScreenActive = false
    private static let hidesInFullScreenKey = "notch.hideInFullScreen"
    private var fullScreenCheck: Task<Void, Never>?
    private var tucksForFullScreen: Bool { hidesInFullScreen && isFullScreenActive }

    @objc private func activeSpaceChanged(_ notification: Notification) {
        // The window list settles after the space animation, so look again once it ends.
        updateFullScreenState()
        fullScreenCheck?.cancel()
        fullScreenCheck = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            self?.updateFullScreenState()
        }
    }

    func updateFullScreenState() {
        let screen = NSScreen.screens.first { screen in
            guard let displayID else { return false }
            return screen.deviceDescription[Self.screenNumber] as? NSNumber == displayID
        }
        let active = hidesInFullScreen && screen.map { FullScreenDetector.isFullScreen(on: $0) } == true
        guard active != isFullScreenActive else { return }
        isFullScreenActive = active
        updateRevealMonitors()
        updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
    }

    /// Opens and closes the panel from any app. When it opens the panel, Esc and ⌘1–⌘8 work in the
    /// panel too; opening it by pointer leaves those keys to the frontmost app.
    @Published var panelShortcut: PanelShortcut {
        didSet {
            guard panelShortcut != oldValue else { return }
            defaults.set(panelShortcut.rawValue, forKey: Self.panelShortcutKey)
            registerPanelShortcut()
        }
    }
    @Published private(set) var panelShortcutFailed = false
    private static let panelShortcutKey = "notch.shortcut"
    private var hotKeys: GlobalHotKeys?
    private static let toggleHotKeyID: UInt32 = 1
    private static let escapeHotKeyID: UInt32 = 2
    /// Home, every app pinned, and App Manager: one key per tab the selector can show.
    private static let tabKeyCodes = Array([kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
                                            kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].prefix(NotchTab.apps.count + 2))
    private static let tabHotKeyIDs = tabKeyCodes.indices.map { UInt32(11 + $0) }

    /// The tabs in the expanded panel's selector, in order.
    var selectorTabs: [NotchTab] { [.home] + pinnedApps + [.appManager] }

    private func registerPanelShortcut() {
        guard let hotKeys else { return }
        hotKeys.unregister(id: Self.toggleHotKeyID)
        guard let key = panelShortcut.key else {
            panelShortcutFailed = false
            return
        }
        panelShortcutFailed = !hotKeys.register(id: Self.toggleHotKeyID, code: key.code, modifiers: key.modifiers) {
            [weak self] in self?.toggleFromKeyboard()
        }
    }

    private func toggleFromKeyboard() {
        if isExpanded {
            setExpanded(false)
            return
        }
        hoverTask?.cancel()
        setExpanded(true)
        guard let hotKeys else { return }
        hotKeys.register(id: Self.escapeHotKeyID, code: kVK_Escape, modifiers: 0) { [weak self] in self?.handleEscape() }
        for (index, id) in Self.tabHotKeyIDs.enumerated() {
            hotKeys.register(id: id, code: Self.tabKeyCodes[index], modifiers: cmdKey) { [weak self] in
                guard let self, index < self.selectorTabs.count else { return }
                self.selectedTab = self.selectorTabs[index]
            }
        }
    }

    private func releasePanelKeys() {
        hotKeys?.unregister(id: Self.escapeHotKeyID)
        Self.tabHotKeyIDs.forEach { hotKeys?.unregister(id: $0) }
    }

    @Published private(set) var isTucked = false
    static let tuckDelay: TimeInterval = 0.4
    static let peekDuration: TimeInterval = 1.5
    private static let autoHideKey = "notch.autoHide"
    private var revealMonitors: [Any] = []
    private var tuckTask: Task<Void, Never>?
    private var revealedFrame: NSRect = .zero
    private var revealHotZone: NSRect = .zero

    let lyrics = LyricsPlayback()
    let systemStatus = SystemStatus()
    private let defaults: UserDefaults
    private var panel: NotchPanel?
    private var belowNotchLyricsPanel: NSPanel?
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var lyricsMenuItem: NSMenuItem?
    private var panelMenuItem: NSMenuItem?
    private var timerMenuItem: NSMenuItem?
    private var keepAwakeMenuItem: NSMenuItem?
    private var soundsMenuItem: NSMenuItem?
    private var displayID: NSNumber?
    private var displayOptionsByNumber: [NSNumber: DisplayOption] = [:]
    private var hoverTask: Task<Void, Never>?
    private var toggleTransition: Task<Void, Never>?
    private var dismissalMonitors: [Any] = []

    let buildRevision: String?
    @Published private(set) var updateCheck: UpdateChecker.State = .idle

    /// The first launch opens Settings with a short checklist; it stays until the person finishes it.
    @Published private(set) var showsOnboarding: Bool
    private static let onboardingKey = "onboarding.completed"
    @Published private(set) var isAccessibilityTrusted = AXIsProcessTrusted()

    func finishOnboarding() {
        showsOnboarding = false
        defaults.set(true, forKey: Self.onboardingKey)
    }

    func refreshAccessibilityTrust() {
        let trusted = AXIsProcessTrusted()
        if isAccessibilityTrusted != trusted { isAccessibilityTrusted = trusted }
    }

    func openAccessibilitySettings() {
        // Asking once adds Boughmate to the list, so the person only has to switch it on.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Whether Boughmate opens at login. Read again whenever Settings shows it, because the
    /// person can also change it in System Settings.
    @Published private(set) var loginItemState = LoginItem.State.unavailable
    @Published private(set) var loginItemFailed = false

    func refreshLoginItemState() {
        let state = LoginItem.state
        if loginItemState != state { loginItemState = state }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginItemFailed = false
        } catch {
            loginItemFailed = true
        }
        refreshLoginItemState()
    }

    func checkForUpdates(onlyIfNeeded: Bool = false) async {
        if onlyIfNeeded {
            guard case .idle = updateCheck else { return }
        }
        guard !updateCheck.isChecking else { return }
        updateCheck = .checking
        do {
            updateCheck = .finished(try await UpdateChecker.check(currentRevision: buildRevision, channel: .current))
        } catch is CancellationError {
            updateCheck = .idle
        } catch {
            updateCheck = .failed
        }
    }

    init(defaults: UserDefaults = .standard, buildRevision: String? = nil) {
        self.buildRevision = buildRevision
        let savedApps = defaults.stringArray(forKey: Self.pinnedAppsKey)
        pinnedApps = savedApps.map { names in NotchTab.apps.filter { names.contains($0.rawValue) } }
            ?? NotchTab.defaultPinnedApps
        homeShowsCodex = defaults.object(forKey: "home.ai.codex") as? Bool ?? true
        countdown = TimerModel(defaults: defaults)
        homeShowsClaude = defaults.object(forKey: "home.ai.claude") as? Bool ?? true
        homeAIFocus = AIUsageFocus(rawValue: defaults.string(forKey: "home.ai.focus") ?? "") ?? .recent
        meetingReminderEnabled = defaults.object(forKey: Self.meetingReminderKey) as? Bool ?? true
        let savedLead = defaults.object(forKey: Self.meetingReminderLeadKey) as? Int
        meetingReminderLead = savedLead.flatMap { MeetingReminder.leadChoices.contains($0) ? $0 : nil }
            ?? MeetingReminder.defaultLeadMinutes
        let savedRefreshInterval = defaults.integer(forKey: "codex.usage.refreshMinutes")
        codexRefreshMinutes = CodexUsage.refreshIntervals.contains(savedRefreshInterval)
            ? savedRefreshInterval : CodexUsage.defaultRefreshInterval
        let savedHome = defaults.data(forKey: Self.homeLayoutKey).flatMap {
            try? JSONDecoder().decode(HomeLayout.self, from: $0)
        }
        homeLayout = savedHome.map { HomeLayout(cards: $0.cards) } ?? HomeLayout()
        self.defaults = defaults
        settingsLanguage = defaults.string(forKey: "notch.settingsLanguage")
            .flatMap(SettingsLanguage.init(rawValue:)) ?? .traditionalChinese
        let storedContent = defaults.string(forKey: Self.compactContentKey) ?? ""
        let legacyMusic = CompactMusicPreview(rawValue: storedContent)
        let legacyMetric = CompactStatusMetric(rawValue: storedContent)
        let savedMetrics = defaults.stringArray(forKey: Self.compactStatusMetricsKey) ?? []
        var seenMetrics: Set<CompactStatusMetric> = []
        let validMetrics = savedMetrics.compactMap(CompactStatusMetric.init(rawValue:))
            .filter { seenMetrics.insert($0).inserted }
        let defaultMetrics: [CompactStatusMetric] = [.cpu, .memory, .battery, .thermal]
        compactStatusMetrics = legacyMetric.map { [$0] } ?? (validMetrics.isEmpty ? defaultMetrics : validMetrics)
        let storedMusic = defaults.string(forKey: Self.compactMusicPreviewKey) ?? ""
        compactMusicPreview = legacyMusic ?? CompactMusicPreview(rawValue: storedMusic) ?? .title
        let storedPlacement = defaults.string(forKey: Self.compactLyricsPlacementKey) ?? ""
        compactLyricsPlacement = CompactLyricsPlacement(rawValue: storedPlacement) ?? .inNotch
        if let content = CompactContent(rawValue: storedContent) {
            compactContent = content
        } else if legacyMusic != nil {
            compactContent = .music
        } else if legacyMetric != nil {
            compactContent = .status
        } else {
            compactContent = .automatic
        }
        compactStatusWidthOffset = defaults.double(forKey: Self.compactStatusWidthOffsetKey)
        let savedStatusHeight = defaults.object(forKey: Self.compactStatusHeightKey) as? Double ??
            Self.defaultCompactStatusHeight
        let range = Self.compactStatusHeightRange
        if defaults.bool(forKey: Self.compactStatusIconsOnlyKey) {
            // The former icon-only style becomes the thinnest point of the shared thickness range.
            statusHeightPreference = range.lowerBound
            defaults.set(Double(range.lowerBound), forKey: Self.compactStatusHeightKey)
        } else {
            statusHeightPreference = min(range.upperBound, max(range.lowerBound, savedStatusHeight))
        }
        defaults.removeObject(forKey: Self.compactStatusIconsOnlyKey)
        defaults.removeObject(forKey: "pet.noticeAlerts") // The pet now always carries new notices.
        defaults.removeObject(forKey: "pet.size") // The pet now follows the bar's thickness.
        compactDiscEnabled = (defaults.object(forKey: "notch.compactDiscEnabled") as? Bool) ?? true
        let oldLyricsKeys = ["notch.browserLyricsEnabled", "notch.lyricsEnabled"]
        let previousLyricsPreference = oldLyricsKeys.lazy.compactMap { defaults.object(forKey: $0) as? Bool }.first
        lyricsEnabled = (defaults.object(forKey: Self.lyricsPreferenceKey) as? Bool) ?? previousLyricsPreference ?? false
        preferredDisplayID = defaults.string(forKey: "notch.preferredDisplayID")
        let previousWidth: Double? = switch defaults.string(forKey: "notch.width") {
        case "窄": -20 // i18n-ignore: legacy saved value
        case "寬": 44 // i18n-ignore: legacy saved value
        default: nil
        }
        let savedWidth = defaults.object(forKey: "notch.widthAdjustment") as? Double ?? previousWidth ?? 0
        widthAdjustment = min(Self.widthRange.upperBound, max(Self.widthRange.lowerBound, savedWidth))
        let savedThickness = defaults.object(forKey: "notch.thickness") as? Double ?? 28
        thickness = min(Self.thicknessRange.upperBound, max(Self.thicknessRange.lowerBound, savedThickness))
        let savedDelay = defaults.object(forKey: "notch.hoverDelay") as? Double ?? 0.4
        hoverDelay = min(Self.hoverDelayRange.upperBound, max(Self.hoverDelayRange.lowerBound, savedDelay))
        let savedTrigger = defaults.string(forKey: "notch.trigger") ?? ""
        let legacyTrigger: [String: NotchTrigger] = ["點擊": .click, "滑鼠停留": .hover] // i18n-ignore
        trigger = NotchTrigger(rawValue: savedTrigger) ?? legacyTrigger[savedTrigger] ?? .click
        let savedMotion = defaults.string(forKey: "notch.motion") ?? ""
        let legacyMotion: [String: NotchMotion] = ["標準": .standard, "平穩": .smooth, "關閉": .off] // i18n-ignore
        motion = NotchMotion(rawValue: savedMotion) ?? legacyMotion[savedMotion] ?? .standard
        lyricTransition = LyricTransition(rawValue: defaults.string(forKey: "notch.lyricTransition") ?? "") ?? .rise
        backgroundTheme = defaults.string(forKey: "notch.backgroundTheme")
            .flatMap(NotchBackgroundTheme.init(rawValue:)) ?? .classic
        playbackTheme = PlaybackTheme(rawValue: defaults.string(forKey: "notch.playbackTheme") ?? "") ?? .mint
        codexNoticesEnabled = defaults.bool(forKey: "notifications.codex")
        claudeNoticesEnabled = defaults.bool(forKey: "notifications.claude")
        var savedEventDates: [NotchNotice.Source: Date] = [:]
        for source in NotchNotice.Source.allCases {
            let seconds = defaults.double(forKey: "notifications.lastEvent." + source.rawValue)
            if seconds > 0 { savedEventDates[source] = Date(timeIntervalSince1970: seconds) }
        }
        lastAgentEventDates = savedEventDates
        var savedHookDates: [NotchNotice.Source: Date] = [:]
        for source in NotchNotice.Source.allCases {
            let seconds = defaults.double(forKey: "notifications.hooksWritten." + source.rawValue)
            if seconds > 0 { savedHookDates[source] = Date(timeIntervalSince1970: seconds) }
        }
        hooksWrittenDates = savedHookDates
        approvesInNotch = defaults.object(forKey: "notifications.approveInNotch") as? Bool ?? true
        petEnabled = defaults.object(forKey: "pet.enabled") as? Bool ?? true
        selectedPetID = defaults.string(forKey: "pet.species") ?? ""
        automaticNoticeBanner = defaults.bool(forKey: "notifications.automaticBanner")
        quietInMeetings = defaults.object(forKey: "notifications.quietInMeetings") as? Bool ?? true
        compactAgentsEnabled = defaults.object(forKey: "notifications.compactAgents") as? Bool ?? true
        let savedNoticeSize = defaults.object(forKey: "notifications.size") as? Double
        let legacyNoticeSize: [String: CGFloat] = ["small": 20, "regular": 24, "large": 30]
        noticeSize = savedNoticeSize.flatMap { value in
            guard value.isFinite else { return nil }
            return min(Self.noticeSizeRange.upperBound, max(Self.noticeSizeRange.lowerBound, CGFloat(value.rounded())))
        } ?? legacyNoticeSize[defaults.string(forKey: "notifications.badgeSize") ?? ""] ?? Self.defaultNoticeSize
        noticeStyle = defaults.string(forKey: "notifications.style").flatMap(NoticeStyle.init(rawValue:)) ?? .glass
        sounds = AlertSoundPlayer(defaults: defaults)
        autoHide = defaults.object(forKey: Self.autoHideKey) as? Bool ?? false
        hidesInFullScreen = defaults.object(forKey: Self.hidesInFullScreenKey) as? Bool ?? true
        panelShortcut = defaults.string(forKey: Self.panelShortcutKey).flatMap(PanelShortcut.init(rawValue:)) ?? .off
        showsOnboarding = !defaults.bool(forKey: Self.onboardingKey)
        super.init()
        // The panel follows the countdown only when it appears or leaves; the views showing the
        // time observe it directly.
        countdown.onActiveChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize() }
        }
        calendarModel.onChange = { [weak self] in self?.updateMeetingReminder() }
        keepAwake.onChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.isExpanded { self.updatePanelSize() }
        }
        countdown.onFinish = { [weak self] in
            self?.sounds.play(.timer)
            self?.peek()
        }
        sounds.onEnabledChange = { [weak self] isEnabled in
            self?.soundsMenuItem?.state = isEnabled ? .on : .off
        }

        if legacyMusic != nil || legacyMetric != nil {
            if let legacyMusic {
                defaults.set(legacyMusic.rawValue, forKey: Self.compactMusicPreviewKey)
            }
            if let legacyMetric {
                defaults.set([legacyMetric.rawValue], forKey: Self.compactStatusMetricsKey)
            }
            defaults.set(compactContent.rawValue, forKey: Self.compactContentKey)
        }

        if previousLyricsPreference != nil {
            defaults.set(lyricsEnabled, forKey: Self.lyricsPreferenceKey)
            oldLyricsKeys.forEach { defaults.removeObject(forKey: $0) }
        }
        if defaults.object(forKey: "notch.width") != nil {
            defaults.set(widthAdjustment, forKey: "notch.widthAdjustment")
            defaults.removeObject(forKey: "notch.width")
        }
        if legacyTrigger[savedTrigger] != nil {
            defaults.set(trigger.rawValue, forKey: "notch.trigger")
        }
        if legacyMotion[savedMotion] != nil {
            defaults.set(motion.rawValue, forKey: "notch.motion")
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = NotchPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.acceptsMouseMovedEvents = true
        // Every theme draws white content on a dark surface; keep system controls such as
        // spinners and context menus dark too when macOS is in Light mode.
        panel.appearance = NSAppearance(named: .darkAqua)
        let hostingView = NotchHostingView(rootView: NotchView(controller: self))
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        panel.contentView = hostingView
        self.panel = panel
        lyrics.didChange = { [weak self] in
            guard let self else { return }
            let track = self.lyrics.track
            let hadTrack = self.hasCompactTrack
            let previousPreview = self.resolvedCompactContent
            let showedDisc = self.showsCompactDisc
            self.hasCompactTrack = track != nil
            self.isCompactTrackPlaying = track.map { $0.playing != false } ?? false
            let previewChanged = self.resolvedCompactContent != previousPreview
            let discChanged = self.showsCompactDisc != showedDisc
            if previewChanged && !self.isExpanded {
                self.hoverTask?.cancel()
                self.hoverTask = nil
                self.supplementalStatusClosingUntil = nil
                self.updatePanelObservation()
            }
            let lyricsVisibilityChanged = self.showsLyricsBelowNotch != (self.belowNotchLyricsPanel?.isVisible ?? false)
            if !self.isResizingForToggle &&
                (lyricsVisibilityChanged ||
                 (!self.isExpanded && (previewChanged || discChanged || hadTrack != self.hasCompactTrack)) ||
                 (self.isExpanded && self.selectedTab == .music && hadTrack != self.hasCompactTrack)) {
                self.positionPanel()
            }
            self.objectWillChange.send()
        }
        updateDisplayOptions()
        positionPanel()
        panel.orderFrontRegardless()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(receiveCodexEvent(_:)), name: NotchNotice.agentEvent, object: nil
        )
        startApprovalServer()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(receiveClaudeUsage(_:)), name: ClaudeUsage.updated, object: nil
        )
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(workspaceVisibilityChanged(_:)), name: name, object: nil)
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(activeSpaceChanged(_:)), name: name, object: nil)
        }
        reloadClaudeUsage()
        // The reminder reads events only with access already granted; it never asks for it.
        if meetingReminderEnabled && CalendarModel.currentAccess() == .granted { calendarModel.activate() }
        hotKeys = GlobalHotKeys()
        registerPanelShortcut()
        installStatusItem()
        updatePanelObservation()
        updateFullScreenState()
        updateRevealMonitors()
        updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        if showsOnboarding {
            settingsCategory = .general
            showSettings()
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        updateDisplayOptions()
        positionPanel()
        panel?.orderFrontRegardless()
        updateFullScreenState()
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        // Waiting hooks hand their requests back to the agents' own windows.
        approvalServer?.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        agentSessionExpiry?.cancel()
        quotaResetTask?.cancel()
        meetingReminderTask?.cancel()
        meetingBannerTask?.cancel()
        noticeTimeout?.cancel()
        noticeLifetimeTask?.cancel()
        cancelNoticeExit()
        toggleTransition?.cancel()
        hoverTask?.cancel()
        tuckTask?.cancel()
        fullScreenCheck?.cancel()
        hotKeys?.unregisterAll()
        dismissalMonitors.forEach(NSEvent.removeMonitor)
        revealMonitors.forEach(NSEvent.removeMonitor)
        systemStatus.setActive(false)
        lyrics.stop()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "Boughmate")
        item.button?.toolTip = "Boughmate"
        statusItem = item
        updateStatusMenu(for: item)
    }

    private func updateStatusMenu(for item: NSStatusItem) {
        let menu = NSMenu()
        // The panel and timer items change with their state, so they are filled in as the menu opens.
        menu.delegate = self
        let panelItem = NSMenuItem(title: "", action: #selector(togglePanelFromMenu), keyEquivalent: "")
        panelItem.target = self
        menu.addItem(panelItem)
        panelMenuItem = panelItem
        let timerItem = NSMenuItem(title: settingsLanguage.text("計時器"), action: nil, keyEquivalent: "")
        timerItem.submenu = NSMenu()
        menu.addItem(timerItem)
        timerMenuItem = timerItem
        let keepAwakeItem = NSMenuItem(title: settingsLanguage.text("保持喚醒"), action: nil, keyEquivalent: "")
        keepAwakeItem.submenu = NSMenu()
        menu.addItem(keepAwakeItem)
        keepAwakeMenuItem = keepAwakeItem
        updateDynamicMenuItems()
        menu.addItem(.separator())
        let settings = NSMenuItem(title: settingsLanguage.text("設定⋯"), action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let lyricsItem = NSMenuItem(title: settingsLanguage.text("同步歌詞（LRCLIB）"),
                                    action: #selector(toggleLyrics), keyEquivalent: "")
        lyricsItem.target = self
        lyricsItem.state = lyricsEnabled ? .on : .off
        menu.addItem(lyricsItem)
        lyricsMenuItem = lyricsItem
        // Sounds can be switched off in one click, without opening Settings.
        let soundsItem = NSMenuItem(title: settingsLanguage.text("提示音"), action: #selector(toggleAlertSounds),
                                    keyEquivalent: "")
        soundsItem.target = self
        soundsItem.state = sounds.isEnabled ? .on : .off
        menu.addItem(soundsItem)
        soundsMenuItem = soundsItem
        menu.addItem(.separator())
        let quit = NSMenuItem(title: settingsLanguage.text("結束 Boughmate"), action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        item.menu = menu
    }

    /// Titles that follow the panel and the countdown, refreshed each time the menu opens.
    private func updateDynamicMenuItems() {
        let language = settingsLanguage
        panelMenuItem?.title = language.text(isExpanded ? "收合面板" : "展開面板")
        if let submenu = keepAwakeMenuItem?.submenu {
            submenu.removeAllItems()
            keepAwakeMenuItem?.state = keepAwake.isOn ? .on : .off
            if let status = keepAwake.status(language: language) {
                submenu.addItem(withTitle: status, action: nil, keyEquivalent: "").isEnabled = false
                let off = NSMenuItem(title: language.text("關閉"), action: #selector(turnOffKeepAwake), keyEquivalent: "")
                off.target = self
                submenu.addItem(off)
                submenu.addItem(.separator())
            }
            for (index, duration) in KeepAwake.choices.enumerated() {
                let item = NSMenuItem(title: KeepAwake.title(duration, language: language),
                                      action: #selector(keepAwakeFromMenu(_:)), keyEquivalent: "")
                item.target = self
                item.tag = index
                submenu.addItem(item)
            }
        }
        guard let submenu = timerMenuItem?.submenu else { return }
        submenu.removeAllItems()
        let timer = countdown.timer
        switch timer.state {
        case .idle, .finished:
            if timer.state == .finished, let focus = timer.focus {
                let next = NSMenuItem(title: NotchTimerView.nextTitle(focus, language: language),
                                      action: #selector(advanceFocusFromMenu), keyEquivalent: "")
                next.target = self
                submenu.addItem(next)
                let end = NSMenuItem(title: language.text("結束"), action: #selector(cancelTimerFromMenu), keyEquivalent: "")
                end.target = self
                submenu.addItem(end)
                return
            }
            for seconds in CountdownTimer.presets {
                let item = NSMenuItem(title: language.format("%@ 分", "\(Int(seconds / 60))"),
                                      action: #selector(startTimerPreset(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = seconds
                submenu.addItem(item)
            }
            submenu.addItem(.separator())
            let focus = NSMenuItem(title: language.format("專注 %@ 分", "\(Int(countdown.focusLength / 60))"),
                                   action: #selector(startFocusFromMenu), keyEquivalent: "")
            focus.target = self
            submenu.addItem(focus)
        case .running, .paused:
            let remaining = CountdownTimer.clock(timer.remaining(at: .now))
            let status = if let focus = timer.focus {
                language.format(timer.isRunning ? "%@剩餘 %@" : "%@已暫停，剩餘 %@",
                                NotchTimerView.phaseTitle(focus.kind, language: language), remaining)
            } else {
                language.format(timer.isRunning ? "計時器剩餘 %@" : "計時器已暫停，剩餘 %@", remaining)
            }
            submenu.addItem(withTitle: status, action: nil, keyEquivalent: "").isEnabled = false
            let pause = NSMenuItem(title: language.text(timer.isRunning ? "暫停" : "繼續"),
                                   action: #selector(toggleTimerFromMenu), keyEquivalent: "")
            pause.target = self
            submenu.addItem(pause)
            let cancel = NSMenuItem(title: language.text(timer.focus == nil ? "取消" : "結束"),
                                    action: #selector(cancelTimerFromMenu), keyEquivalent: "")
            cancel.target = self
            submenu.addItem(cancel)
        }
    }

    @objc private func togglePanelFromMenu() { toggle() }

    @objc private func keepAwakeFromMenu(_ item: NSMenuItem) {
        keepAwake.turnOn(for: KeepAwake.choices[item.tag])
    }

    @objc private func turnOffKeepAwake() { keepAwake.turnOff() }

    @objc private func startTimerPreset(_ item: NSMenuItem) {
        guard let seconds = item.representedObject as? TimeInterval else { return }
        countdown.setMode(.timer)
        countdown.setDuration(seconds)
        countdown.start()
    }

    @objc private func startFocusFromMenu() {
        countdown.setMode(.focus)
        countdown.start()
    }

    @objc private func advanceFocusFromMenu() { countdown.advance() }

    @objc private func toggleTimerFromMenu() {
        if countdown.timer.isRunning { countdown.pause() } else { countdown.start() }
    }

    @objc private func cancelTimerFromMenu() { countdown.reset() }

    @objc private func toggleLyrics() {
        lyricsEnabled.toggle()
    }

    @objc private func toggleAlertSounds() {
        sounds.isEnabled.toggle()
    }

    private var visibleHomeCards: [HomeLayout.Card] {
        isExpanded && selectedTab == .home ? homeLayout.cards : []
    }

    private var visibleGalleryKinds: [HomeLayout.Kind] {
        guard isExpanded, selectedTab == .home, isEditingHome, isShowingCardGallery else { return [] }
        return HomeLayout.Kind.allCases.filter { kind in !homeLayout.cards.contains { $0.kind == kind } }
    }

    private var observesPlayback: Bool {
        lyricsEnabled || (isExpanded && selectedTab == .music) ||
            visibleHomeCards.contains { $0.kind == .music } || visibleGalleryKinds.contains(.music) ||
            (!isExpanded && observesCompactMusic)
    }

    /// The displays are off, or another user has the session, so nothing on screen can show a reading.
    @Published private var areScreensAsleep = false
    @Published private var isSessionInactive = false
    var canReadPanel: Bool { !areScreensAsleep && !isSessionInactive }

    @objc private func workspaceVisibilityChanged(_ notification: Notification) {
        let couldRead = canReadPanel
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: areScreensAsleep = true
        case NSWorkspace.screensDidWakeNotification: areScreensAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: isSessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: isSessionInactive = false
        default: return
        }
        if canReadPanel != couldRead { updatePanelObservation() }
        if canReadPanel { updateMeetingReminder() }
    }

    private func updatePanelObservation() {
        let statusIsVisible = isExpanded && selectedTab == .status
        let homeCards = visibleHomeCards
        let homeKinds = homeCards.map(\.kind) + visibleGalleryKinds
        let displaysStatus = statusIsVisible || homeKinds.contains(where: \.isSystem) ||
            (!isExpanded && showsStatusSummary && displayedCompactMetrics.contains(where: \.isSystem))
        let compactShowsDetails = !isExpanded && showsStatusSummary &&
            (displayedCompactMetrics.contains(.disk) || displayedCompactMetrics.contains(.network))
        let homeShowsDetails = homeKinds.contains(.disk) || homeKinds.contains(.network)
        // Sampling stops while the displays sleep: no one can read the panel, and it saves power.
        systemStatus.setActive(displaysStatus && canReadPanel,
                               includesStorageAndNetwork: statusIsVisible || compactShowsDetails || homeShowsDetails,
                               showsTrends: statusIsVisible || homeCards.contains { card in
                                   card.width >= 3 && [.cpu, .memory, .network].contains(card.kind)
                               })
        lyrics.setLyricsEnabled(lyricsEnabled)
        if observesPlayback {
            if lyrics.connection == .off { lyrics.start() }
        } else if lyrics.connection != .off {
            lyrics.stop()
        }
    }

    func reconnectPlayback() {
        guard observesPlayback else { return }
        lyrics.stop()
        lyrics.start()
    }

    func showMusicSettings() {
        settingsCategory = .music
        showSettings()
    }

    func toggle() {
        hoverTask?.cancel()
        setExpanded(!isExpanded)
    }

    func togglePinnedApp(_ app: NotchTab) {
        guard NotchTab.apps.contains(app) else { return }
        let shouldPin = !pinnedApps.contains(app)
        pinnedApps = NotchTab.apps.filter { $0 == app ? shouldPin : pinnedApps.contains($0) }
        defaults.set(pinnedApps.map(\.rawValue), forKey: Self.pinnedAppsKey)
    }

    private func updatePanelSize() {
        hoverTask?.cancel()
        showsSupplementalStatus = false
        supplementalStatusClosingUntil = nil
        positionPanel()
        peek()
    }

    private func setExpanded(_ expanded: Bool) {
        toggleTransition?.cancel()
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0
            : motion.duration(expanding: expanded)
        isResizingForToggle = duration > 0
        isExpanded = expanded
        showsSupplementalStatus = false
        supplementalStatusClosingUntil = nil
        if expanded {
            cancelNoticeExit()
            tuckTask?.cancel()
            tuckTask = nil
            isTucked = false
        }
        if !expanded {
            isEditingHome = false
            releasePanelKeys()
        }
        updatePanelObservation()
        if expanded {
            startMonitoringDismissal()
        } else {
            dismissalMonitors.forEach(NSEvent.removeMonitor)
            dismissalMonitors.removeAll()
        }
        positionPanel(duration: duration)
        if !expanded { updateAutoHide(pointer: NSEvent.mouseLocation) }
        scheduleNoticeTimeout()
        guard duration > 0 else { return }
        toggleTransition = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.12)) { self.isResizingForToggle = false }
            self.positionPanel()
            self.scheduleNoticeTimeout()
        }
    }

    private func startMonitoringDismissal() {
        guard dismissalMonitors.isEmpty else { return }
        let mouseDown: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // AppKit delivers these monitor callbacks on the main thread.
        let local = NSEvent.addLocalMonitorForEvents(matching: [mouseDown, .keyDown]) { [weak self] event in
            guard let self, self.isExpanded else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }
                self.handleEscape()
                return nil
            }
            if let window = event.window, window === self.panel || window === self.settingsWindow {
                return event
            }
            self.setExpanded(false)
            return event
        }
        let outsideClick = NSEvent.addGlobalMonitorForEvents(matching: mouseDown) { [weak self] _ in
            guard let self, self.isExpanded else { return }
            self.setExpanded(false)
        }
        let globalEscape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, self.isExpanded else { return }
            self.handleEscape()
        }
        dismissalMonitors = [local, outsideClick, globalEscape].compactMap { $0 }
    }

    /// Escape steps back one level: it leaves Home editing first, then collapses the panel.
    private func handleEscape() {
        if isEditingHome {
            isEditingHome = false
        } else {
            setExpanded(false)
        }
    }

    @objc func showSettings() {
        hoverTask?.cancel()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 500),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = settingsLanguage.text("Boughmate 設定")
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 540, height: 360)
            let content = NSHostingView(rootView: NotchSettingsView(controller: self))
            content.sizingOptions = []
            window.contentView = content
            window.center()
            // While settings is active, pointer movement reaches the app only through its key window.
            window.acceptsMouseMovedEvents = true
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private var keepsRevealed: Bool {
        isExpanded || notices.visible != nil || meetingBanner != nil || (!autoHide && !tucksForFullScreen)
    }

    /// Briefly shows a tucked notch so size adjustments are visible on the real panel.
    private func peek() {
        guard autoHide || tucksForFullScreen, !isExpanded else { return }
        tuckTask?.cancel()
        tuckTask = nil
        setTucked(false)
        scheduleTuck(after: Self.peekDuration)
    }

    private func scheduleTuck(after delay: TimeInterval) {
        guard tuckTask == nil else { return }
        tuckTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.tuckTask = nil
            self.updateAutoHide(pointer: NSEvent.mouseLocation, immediate: true)
        }
    }

    /// Reveals the tucked notch when the pointer touches its hot zone, and tucks it after the pointer leaves.
    func updateAutoHide(pointer: NSPoint, immediate: Bool = false) {
        let revealed = !isTucked
        let wantsReveal = keepsRevealed ||
            (revealed ? revealedFrame.insetBy(dx: -12, dy: -12).contains(pointer) : revealHotZone.contains(pointer))
        if wantsReveal {
            tuckTask?.cancel()
            tuckTask = nil
            setTucked(false)
        } else if revealed {
            if immediate {
                tuckTask?.cancel()
                tuckTask = nil
                setTucked(true)
            } else {
                scheduleTuck(after: Self.tuckDelay)
            }
        }
    }

    private func setTucked(_ tucked: Bool) {
        guard isTucked != tucked else { return }
        if tucked {
            hoverTask?.cancel()
            showsSupplementalStatus = false
            supplementalStatusClosingUntil = nil
        }
        isTucked = tucked
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0
            : motion.duration(expanding: !tucked)
        positionPanel(duration: duration, timing: tucked ? .easeIn : .easeOut)
    }

    private func updateRevealMonitors() {
        revealMonitors.forEach(NSEvent.removeMonitor)
        revealMonitors.removeAll()
        guard autoHide || tucksForFullScreen, panel != nil else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        // AppKit delivers these monitor callbacks on the main thread.
        let global = NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in
            self?.updateAutoHide(pointer: NSEvent.mouseLocation)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in
            self?.updateAutoHide(pointer: NSEvent.mouseLocation)
            return event
        }
        revealMonitors = [global, local].compactMap { $0 }
    }

    func hoverChanged(_ isInside: Bool) {
        hoverTask?.cancel()
        hoverTask = nil
        updateAutoHide(pointer: NSEvent.mouseLocation)
        guard isInside else {
            if showsSupplementalStatus { setSupplementalStatus(false) }
            return
        }
        // The supplemental row uses hover in Status; a click opens the full panel.
        let showsSupplemental = canShowSupplementalStatus
        guard !isExpanded, !isResizingForToggle, showsSupplemental || trigger == .hover else { return }
        if showsSupplemental, let closingUntil = supplementalStatusClosingUntil,
           ContinuousClock.now < closingUntil {
            setSupplementalStatus(true)
            return
        }
        let delay = showsSupplemental ? 0.2 : hoverDelay
        hoverTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.hoverTask = nil
            if showsSupplemental {
                guard self.canShowSupplementalStatus else { return }
                self.setSupplementalStatus(true)
            } else {
                self.setExpanded(true)
            }
        }
    }

    private func setSupplementalStatus(_ visible: Bool) {
        guard showsSupplementalStatus != visible else { return }
        let duration = supplementalStatusMotion
        showsSupplementalStatus = visible
        supplementalStatusClosingUntil = visible ? nil : ContinuousClock.now + .seconds(duration)
        positionPanel(duration: duration, timing: .easeOut)
    }

    private static let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")

    private func persistentID(for displayNumber: NSNumber) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayNumber.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func updateDisplayOptions() {
        let screens = NSScreen.screens
        let nameCounts = Dictionary(grouping: screens, by: \.localizedName)
        displayOptionsByNumber.removeAll(keepingCapacity: true)
        let options: [DisplayOption] = screens.enumerated().compactMap { index, screen in
            guard let number = screen.deviceDescription[Self.screenNumber] as? NSNumber,
                  let id = persistentID(for: number) else { return nil }
            let name = screen.localizedName
            let title = nameCounts[name, default: []].count > 1
                ? settingsLanguage.format("%@（螢幕 %@）", name, "\(index + 1)") : name
            let option = DisplayOption(id: id, name: title)
            displayOptionsByNumber[number] = option
            return option
        }
        displayOptions = options
        if let displayID, let name = displayOptionsByNumber[displayID]?.name, activeDisplayName != name {
            activeDisplayName = name
        }
    }

    private func positionPanel(duration: TimeInterval = 0,
                               timing: CAMediaTimingFunctionName = .easeOut) {
        let screens = NSScreen.screens
        let preferredScreen = preferredDisplayID.flatMap { id in
            screens.first { screen in
                guard let number = screen.deviceDescription[Self.screenNumber] as? NSNumber else { return false }
                return displayOptionsByNumber[number]?.id == id
            }
        }
        let currentScreen = screens.first { screen in
            guard let displayID else { return false }
            return screen.deviceDescription[Self.screenNumber] as? NSNumber == displayID
        }
        guard let panel, let screen = preferredScreen ?? currentScreen ??
            screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? screens.first else { return }
        let screenNumber = screen.deviceDescription[Self.screenNumber] as? NSNumber
        displayID = screenNumber
        let displayName = screenNumber.flatMap { displayOptionsByNumber[$0]?.name }
            ?? screen.localizedName
        if activeDisplayName != displayName { activeDisplayName = displayName }
        let topInset = screen.safeAreaInsets.top
        if cameraInset != topInset { cameraInset = topInset }
        var centerX = screen.frame.midX
        var automaticWidth: CGFloat = 148
        var minimumWidth: CGFloat = 0
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX {
            centerX = (left.maxX + right.minX) / 2
            minimumWidth = right.minX - left.maxX
            automaticWidth = minimumWidth + 20
        }
        let availableWidth = 2 * min(centerX - screen.frame.minX, screen.frame.maxX - centerX)
        if cameraWidth != minimumWidth { cameraWidth = minimumWidth }
        if availablePanelWidth != availableWidth { availablePanelWidth = availableWidth }
        if !canShowSupplementalStatus, showsSupplementalStatus {
            showsSupplementalStatus = false
            supplementalStatusClosingUntil = nil
        }
        let preferredWidth = max(minimumWidth, automaticWidth + widthAdjustment)
        let availableMainWidth = max(minimumWidth, availableWidth - 2 * compactDiscSpace)
        let nextCollapsedWidth = showsStatusSummary ? compactStatusWidth :
            min(availableMainWidth, showsCompactMusicText ? configuredMusicPreviewWidth : preferredWidth)
        if collapsedWidth != nextCollapsedWidth { collapsedWidth = nextCollapsedWidth }
        let pageWidth: CGFloat
        let pageHeight: CGFloat
        switch selectedTab {
        case .home:
            pageWidth = 488
            pageHeight = NotchHomeView.contentHeight(homeLayout, editing: isEditingHome, gallery: isShowingCardGallery)
        case .appManager:
            pageWidth = NotchView.appManagerWidth
            pageHeight = NotchView.appManagerHeight
        case .timer:
            pageWidth = 440
            pageHeight = NotchTimerView.contentHeight
        case .calendar:
            pageWidth = 488
            pageHeight = NotchCalendarView.contentHeight
        case .keepAwake:
            pageWidth = 440
            pageHeight = NotchKeepAwakeView.contentHeight
        case .aiUsage:
            pageWidth = 488
            pageHeight = NotchAIUsageView.contentHeight(
                sessionCount: agentSessions.count,
                paceCards: NotchAIUsageView.paceCards(codex: codexSnapshot?.windows ?? [], codexReadAt: codexUsageUpdatedAt,
                                                      claude: claudeUsage, now: .now))
        case .status:
            pageWidth = 520
            pageHeight = NotchStatusView.contentHeight
        case .music:
            pageWidth = 440
            pageHeight = lyrics.track == nil
                ? NotchView.idleMusicHeight
                : NotchView.playbackHeight(showsLyrics: lyricsEnabled)
        }
        let expandedWidth = min(availableWidth, max(pageWidth, preferredWidth + 72))
        let expandedHeight = topInset + NotchView.headerHeight + pageHeight
        let contentHeight = showsCompactText ? Self.compactTextHeight :
            (showsCompactLeading && minimumWidth == 0 ? compactDiscDiameter : 0)
        let compactHeight: CGFloat
        if showsStatusSummary {
            compactHeight = compactStatusBaseHeight + (showsSupplementalStatus ? compactStatusRevealHeight : 0)
        } else if showsCompactMusicBesideCamera {
            compactHeight = max(topInset, thickness, Self.compactTextHeight)
        } else {
            compactHeight = topInset + max(thickness, contentHeight)
        }
        let mainWidth = isExpanded ? expandedWidth : collapsedWidth
        // A meeting about to start takes the banner over an agent's notice, which waits beside the
        // bar or on the pet until the meeting's banner goes.
        // A request the notch can answer always shows its card, whatever the banner setting.
        let showsApprovalCard = !isExpanded && meetingBanner == nil && visiblePendingApproval != nil
        if !showsApprovalCard {
            approvalCardShown = nil
        } else if let pending = visiblePendingApproval, approvalCardShown?.connection != pending.connection {
            approvalCardShown = (pending.connection, .now)
        }
        let showsBanner = !isExpanded && (meetingBanner != nil || notices.isReviewing || closingNotice != nil ||
                                         showsApprovalCard ||
                                         (automaticNoticeBanner && notices.visible.map { !$0.isQuiet } == true))
        let baseWidth = mainWidth + compactDiscSpace
        let bannerSpace = showsBanner
            ? (showsApprovalCard ? approvalCardHeight : noticeBannerHeight) + Self.noticeBannerGap : 0
        let bannerWidth = min(showsApprovalCard ? approvalCardWidth : noticeBannerWidth, availableMainWidth)
        // Whole points keep the widened panel symmetric, so its centre never drifts by half a point.
        let bannerInset = showsBanner ? max(0, ((bannerWidth - mainWidth) / 2).rounded(.up)) : 0
        if noticeBannerSpace != bannerSpace { noticeBannerSpace = bannerSpace }
        if noticeBannerInset != bannerInset { noticeBannerInset = bannerInset }
        let sideSpace = max(0, (availableWidth - mainWidth) / 2 - bannerInset)
        // The pet stays inside the collapsed bar's row instead of hanging below it, keeping a
        // recognisable minimum on the thinnest bars. Expanded, it grows to half the panel's body.
        let compactRowHeight = showsStatusSummary ? compactStatusBaseHeight : compactHeight
        let rowSize = min(Self.petSizeRange.upperBound, max(Self.petSizeRange.lowerBound, compactRowHeight))
        let availablePetHeight = isExpanded ? max(0, expandedHeight - topInset - 8) : rowSize
        let expandedPetSize = min(Self.expandedPetMaximum, ((expandedHeight - topInset) / 2).rounded(.down))
        let petTarget = isExpanded ? max(rowSize, expandedPetSize) : rowSize
        let diameter = petEnabled && selectedPet != nil
            ? min(petTarget, availablePetHeight, max(0, sideSpace - Self.noticeGap)) : 0
        let petSpace = diameter > 0 ? diameter + Self.noticeGap : 0
        let compactBodyHeight = compactHeight + bannerSpace
        let bottomSpace = isExpanded ? 0 : max(0, diameter - compactBodyHeight)
        if petWidth != petSpace { petWidth = petSpace }
        if petDiameter != diameter { petDiameter = diameter }
        if petBottomSpace != bottomSpace { petBottomSpace = bottomSpace }
        let noticeSpace: CGFloat
        if showsBanner || (notices.visible == nil && notices.unread == nil && closingNotice == nil) ||
            (petSpace > Self.noticeGap && !notices.isReviewing && closingNotice == nil) {
            noticeSpace = 0
        } else {
            let rowHeight = isExpanded ? expandedNoticeRowHeight : (showsStatusSummary ? compactStatusBaseHeight : compactHeight)
            let ideal = notices.isReviewing || closingNotice != nil ? CGFloat(154)
                : min(rowHeight, noticeSize) + 14 + Self.noticeGap
            noticeSpace = min(ideal, max(0, sideSpace - petSpace))
        }
        if noticeWidth != noticeSpace { noticeWidth = noticeSpace }
        let target = CGSize(width: baseWidth + noticeSpace + petSpace + bannerInset * 2,
                            height: isExpanded ? expandedHeight : compactBodyHeight + bottomSpace)
        let top = screen.frame.maxY
        var targetFrame = NSRect(x: centerX - mainWidth / 2 - compactDiscSpace - bannerInset, y: top - target.height,
                                 width: target.width, height: target.height)
        let tucked = isTucked && !isExpanded
        if !isExpanded {
            revealedFrame = targetFrame
            // A built-in display reveals from the camera housing; an external one from a thin top strip.
            let hotWidth = minimumWidth > 0 ? minimumWidth : collapsedWidth
            let hotHeight = max(topInset, 3)
            // The pointer pinned to the top edge reports y == top, so the zone extends one point past it.
            revealHotZone = NSRect(x: centerX - hotWidth / 2, y: top - hotHeight, width: hotWidth, height: hotHeight + 1)
        }
        if tucked {
            // Slide the unchanged panel above the top edge: a pure translation needs no per-frame relayout.
            targetFrame.origin.y = top
        }
        if shapeSize != targetFrame.size { shapeSize = targetFrame.size }
        let caption = prepareLyricsPanel(below: targetFrame.minY + bottomSpace, centerX: centerX,
                                         mainWidth: mainWidth, availableWidth: availableWidth, level: panel.level)
        // Use the same animator for immediate updates so they supersede any in-flight resize.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            panel.animator().setFrame(targetFrame, display: true)
            panel.animator().alphaValue = tucked ? 0 : 1
            if let caption {
                caption.panel.animator().setFrame(caption.frame, display: true)
            }
        }
    }

    private func prepareLyricsPanel(below top: CGFloat, centerX: CGFloat, mainWidth: CGFloat,
                                    availableWidth: CGFloat, level: NSWindow.Level) -> (panel: NSPanel, frame: NSRect)? {
        guard showsLyricsBelowNotch else {
            if let caption = belowNotchLyricsPanel, caption.isVisible { caption.orderOut(nil) }
            return nil
        }
        let width = min(availableWidth, max(360, mainWidth))
        let height: CGFloat = 36
        let frame = NSRect(x: centerX - width / 2, y: top - height, width: width, height: height)
        let caption: NSPanel
        if let existing = belowNotchLyricsPanel {
            caption = existing
        } else {
            caption = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
            caption.isOpaque = false
            caption.backgroundColor = .clear
            caption.hasShadow = false
            caption.ignoresMouseEvents = true
            caption.appearance = NSAppearance(named: .darkAqua)
            caption.hidesOnDeactivate = false
            caption.level = level
            caption.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let content = NSHostingView(rootView: BelowNotchLyricsView(controller: self))
            content.sizingOptions = []
            caption.contentView = content
            belowNotchLyricsPanel = caption
        }
        if !caption.isVisible {
            caption.setFrame(frame, display: true)
            caption.orderFrontRegardless()
        }
        return (caption, frame)
    }
}

final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NotchController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        updateDynamicMenuItems()
    }
}
