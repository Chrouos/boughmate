import AppKit
import SwiftUI

private struct NotchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Brings the banner out of the notch in the chosen style, and lifts it back in when it leaves.
/// Each style differs in path and timing so the choice is visible at a glance:
/// glass settles into focus and catches a light sweep, fade blooms in place, slide travels the full height,
/// spring pops from small with an overshoot, and still appears without motion.
private struct NoticeDrop: ViewModifier {
    let style: NoticeStyle
    let isLeaving: Bool
    let exitDuration: TimeInterval
    let height: CGFloat
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias DropState = State<Bool>
    private typealias SheenState = State<CGFloat>
    @DropState private var hasEntered = false
    @SheenState private var sheen: CGFloat = 0

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(style: NoticeStyle, isLeaving: Bool, exitDuration: TimeInterval, height: CGFloat) {
        self.style = style
        self.isLeaving = isLeaving
        self.exitDuration = exitDuration
        self.height = height
    }

    private var entry: Animation? {
        switch style {
        case .glass: .easeOut(duration: 0.3)
        case .fade: .easeOut(duration: 0.35)
        case .slide: .easeOut(duration: 0.26)
        case .spring: .spring(response: 0.45, dampingFraction: 0.52)
        case .still: nil
        }
    }

    private var hiddenScale: CGSize {
        switch style {
        case .fade: CGSize(width: 0.98, height: 0.98)
        case .spring: CGSize(width: 0.55, height: 0.55)
        case .glass, .slide, .still: CGSize(width: 1, height: 1)
        }
    }

    private var hiddenOffset: CGFloat {
        switch style {
        case .glass: -height * 0.35
        case .slide: -height * 1.2
        case .spring: -height * 0.2
        case .fade, .still: 0
        }
    }

    func body(content: Content) -> some View {
        let shown = !isLeaving && (hasEntered || entry == nil)
        content
            .overlay {
                if style == .glass { glassSheen }
            }
            .scaleEffect(x: shown ? 1 : hiddenScale.width, y: shown ? 1 : hiddenScale.height, anchor: .top)
            .offset(y: shown ? 0 : hiddenOffset)
            .blur(radius: shown ? 0 : style == .fade ? 6 : style == .glass ? 4 : 0)
            .opacity(shown ? 1 : 0)
            .animation(.easeIn(duration: exitDuration), value: isLeaving)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
            .task {
                guard let entry, !isLeaving else { return }
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
                withAnimation(entry) { hasEntered = true }
                guard style == .glass else { return }
                do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
                withAnimation(.easeInOut(duration: 0.75)) { sheen = 1 }
            }
    }

    /// A soft highlight that crosses the capsule once, like light catching a pane of glass.
    private var glassSheen: some View {
        GeometryReader { geometry in
            // The band starts and ends fully outside the capsule, so only the offset animates and
            // the clip hides it at rest; no opacity switch that would resolve to its end value at once.
            let band = max(24, geometry.size.width * 0.28)
            let reach = band + geometry.size.height
            LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: band, height: geometry.size.height * 2)
                .rotationEffect(.degrees(18))
                .offset(x: -reach + sheen * (geometry.size.width + 2 * reach - band), y: -geometry.size.height / 2)
        }
        .clipShape(Capsule())
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AnimatedLyricLine: View {
    let line: String?
    let style: LyricTransition
    let height: CGFloat
    var alignment: Alignment = .center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mode = reduceMotion ? .off : style
        ZStack {
            if let line {
                Text(verbatim: line)
                    .frame(maxWidth: .infinity, alignment: alignment)
                    .frame(height: height)
                    .id(line)
                    .transition(transition(for: mode))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .animation(mode == .off ? nil : .easeOut(duration: 0.22), value: line)
    }

    private func transition(for mode: LyricTransition) -> AnyTransition {
        switch mode {
        case .rise:
            .asymmetric(insertion: .offset(y: 12).combined(with: .opacity),
                        removal: .offset(y: -12).combined(with: .opacity))
        case .fade: .opacity
        case .off: .identity
        }
    }
}

struct BelowNotchLyricsView: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        if controller.showsLyricsBelowNotch {
            let playback = controller.lyrics
            SteadyTimeline(every: 0.25, paused: playback.track?.playing == false || !controller.isPanelInSight) { date in
                AnimatedLyricLine(line: playback.lyrics?.line(at: playback.position(at: date)),
                                  style: controller.lyricTransition, height: 26)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 12)
                    .shadow(color: .black, radius: 2, y: 1)
                    .shadow(color: .black.opacity(0.85), radius: 4, y: 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct NotchView: View {
    @ObservedObject var controller: NotchController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tabMotion: Animation? {
        guard !reduceMotion else { return nil }
        let duration = controller.tabTransitionDuration
        return duration > 0 ? .easeInOut(duration: duration) : nil
    }

    private var language: SettingsLanguage { controller.settingsLanguage }

    private var accent: Color { controller.playbackTheme.accent }

    private func pageTint(_ tab: NotchTab) -> Color {
        switch tab {
        case .music: accent
        case .aiUsage: NotchAIUsageView.tint
        case .timer: NotchTimerView.tint
        case .calendar: NotchCalendarView.tint
        case .keepAwake: CompactKeepAwakeButton.tint
        case .shelf: NotchShelfView.tint
        case .mirror: NotchMirrorView.tint
        default: NotchStatusView.tint
        }
    }
    static let headerHeight: CGFloat = 56
    /// App Manager wraps its tiles into rows of this many, so each tile keeps its full size.
    static let appManagerColumns = 4
    private static let appTileWidth: CGFloat = 104
    private static let appTileHeight: CGFloat = 84
    private static let appTileSpacing: CGFloat = 10
    private static let appManagerRows = (NotchTab.apps.count + appManagerColumns - 1) / appManagerColumns
    static let appManagerWidth = CGFloat(appManagerColumns) * appTileWidth
        + CGFloat(appManagerColumns - 1) * appTileSpacing + 24
    static let appManagerHeight = CGFloat(appManagerRows) * appTileHeight
        + CGFloat(appManagerRows - 1) * appTileSpacing + 16
    static let idleMusicHeight: CGFloat = 56
    private static let lyricHeight: CGFloat = 41
    private static let playbackSpacing: CGFloat = 10

    static func playbackHeight(showsLyrics: Bool) -> CGFloat {
        134 + (showsLyrics ? lyricHeight + playbackSpacing : 0)
    }
    private let artworkWidth: CGFloat = 44
    private let artworkSpacing: CGFloat = 11

    var body: some View {
        let radius: CGFloat = 18
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
        Button(action: controller.toggle) {
            NotchBackground(theme: controller.backgroundTheme, outline: outline,
                            animateSnow: controller.motion != .off && controller.isPanelInSight)
                .overlay {
                    // Each app page washes the panel in its own colour; the layers cross-fade on tab changes.
                    ZStack {
                        ForEach(NotchTab.apps, id: \.self) { app in
                            outline.fill(LinearGradient(colors: [pageTint(app).opacity(0.05), pageTint(app).opacity(0.2)],
                                                        startPoint: .top, endPoint: .bottom))
                                .opacity(controller.isExpanded && controller.selectedTab == app ? 1 : 0)
                        }
                    }
                    .animation(tabMotion, value: controller.selectedTab)
                    .allowsHitTesting(false)
                }
                .contentShape(outline)
        }
        .buttonStyle(NotchButtonStyle())
        .accessibilityLabel(controller.isExpanded ? language.text("收合 Boughmate") : language.text("展開 Boughmate"))
        .overlay(alignment: .bottom) {
            if !controller.isExpanded && !controller.isResizingForToggle && controller.showsCompactText {
                compactContent.transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if controller.isExpanded && !controller.isResizingForToggle {
                expandedPage
                    .padding(.top, controller.cameraInset + Self.headerHeight)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if controller.isExpanded && !controller.isResizingForToggle {
                // Keep clear of the corner buttons on both sides so the selector stays centred,
                // then drop the selected tab's label too when the tabs do not fit between them.
                let cornerSpace: CGFloat = controller.selectedTab == .home ? 80 : 34
                ViewThatFits(in: .horizontal) {
                    tabSelector(labelsSelected: true)
                    tabSelector(labelsSelected: false)
                }
                    .padding(.horizontal, cornerSpace)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) {
                        if controller.selectedTab == .home {
                            HomeEditToggle(controller: controller)
                        }
                    }
                    .overlay(alignment: .trailing) {
                        Button(action: controller.showSettings) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.82))
                                .frame(width: 28, height: 28)
                                .hoverHighlight(Circle(), resting: 0.07)
                        }
                        .buttonStyle(.plain)
                        .help(language.text("設定"))
                        .accessibilityLabel(language.text("設定"))
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, controller.cameraInset + 8)
            }
        }
        .clipShape(outline)
        .padding(.leading, controller.compactDiscSpace)
        .overlay(alignment: controller.showsStatusSummary ? .topLeading : .leading) {
            if controller.compactDiscSpace > 0 && !controller.isResizingForToggle {
                let diameter = controller.compactDiscDiameter
                // The record comes last so it keeps its place against the bar.
                HStack(spacing: controller.compactDiscGap) {
                    if controller.showsCompactShelf {
                        CompactShelfButton(shelf: controller.shelf, language: language, diameter: diameter) {
                            controller.open(.shelf)
                        }
                    }
                    if controller.showsCompactKeepAwake {
                        CompactKeepAwakeButton(keepAwake: controller.keepAwake, language: language, diameter: diameter)
                    }
                    if let meeting = controller.meetingReminder {
                        CompactMeetingButton(event: meeting, language: language, diameter: diameter,
                                             isVisible: controller.isPanelInSight,
                                             action: controller.showCalendar)
                    }
                    if controller.showsCompactAgents {
                        CompactAgentButton(sessions: AgentSession.ordered(controller.agentSessions.values),
                                           language: language, diameter: diameter) {
                            controller.open(.aiUsage)
                        }
                    }
                    if controller.showsCompactTimer {
                        CompactTimerButton(countdown: controller.countdown, language: language, diameter: diameter,
                                           allowsMotion: !reduceMotion && controller.motion != .off,
                                           isVisible: controller.isPanelInSight,
                                           action: controller.showTimer)
                    }
                    if controller.showsCompactDisc {
                        Button { controller.open(.music) } label: {
                            compactDisc(controller.lyrics,
                                        size: NotchController.compactDiscSize * diameter / NotchController.compactDiscBackgroundSize)
                                .frame(width: diameter, height: diameter)
                                .background(.black, in: Circle())
                                .contentShape(Circle())
                        }
                        .accessibilityLabel(controller.lyrics.track?.playing == true ? language.text("播放中，展開 Boughmate") : language.text("已暫停，展開 Boughmate"))
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, controller.showsStatusSummary
                         ? (controller.compactStatusBaseHeight - diameter) / 2
                         : 0)
            }
        }
        .onHover(perform: controller.hoverChanged)
        .padding(.horizontal, controller.noticeBannerInset)
        .padding(.bottom, controller.noticeBannerSpace)
        .overlay(alignment: .bottom) {
            if controller.noticeBannerSpace > 0, !controller.isResizingForToggle,
               let meeting = controller.meetingBanner {
                meetingBanner(meeting)
                    .modifier(NoticeDrop(style: noticeStyle, isLeaving: false,
                                         exitDuration: controller.noticeExitDuration,
                                         height: controller.noticeBannerHeight))
                    .id("meeting:" + meeting.id)
                    .padding(.leading, controller.compactDiscSpace)
            } else if controller.noticeBannerSpace > 0, !controller.isResizingForToggle, controller.showsTimerBanner {
                timerBanner(controller.countdown.timer)
                    .modifier(NoticeDrop(style: noticeStyle, isLeaving: false,
                                         exitDuration: controller.noticeExitDuration,
                                         height: controller.noticeBannerHeight))
                    .id("timer")
                    .padding(.leading, controller.compactDiscSpace)
            } else if controller.noticeBannerSpace > 0, !controller.isResizingForToggle,
               let notice = controller.closingNotice ?? controller.notices.visible {
                let pending = controller.closingNotice == nil ? controller.visiblePendingApproval : nil
                Group {
                    if let pending {
                        approvalCard(notice, pending)
                    } else {
                        noticeBanner(notice)
                    }
                }
                .modifier(NoticeDrop(style: noticeStyle,
                                     isLeaving: controller.closingNotice != nil,
                                     exitDuration: controller.noticeExitDuration,
                                     height: pending == nil ? controller.noticeBannerHeight : controller.approvalCardHeight))
                .id((pending == nil ? "banner:" : "approval:") + notice.badgeID)
                .padding(.leading, controller.compactDiscSpace)
            }
        }
        .padding(.trailing, controller.noticeWidth)
        .overlay(alignment: .topTrailing) {
            if controller.noticeWidth > 0, !controller.isResizingForToggle,
               let notice = controller.closingNotice ?? controller.notices.current {
                let isLeaving = controller.closingNotice != nil
                let showsSummary = controller.notices.isReviewing || isLeaving
                let rowHeight = controller.isExpanded ? controller.expandedNoticeRowHeight
                    : (controller.showsStatusSummary ? controller.compactStatusBaseHeight
                       : controller.shapeSize.height - controller.petBottomSpace)
                let badgeHeight = min(rowHeight, controller.noticeSize)
                let gap = min(NotchController.noticeGap, max(0, controller.noticeWidth - badgeHeight))
                let width = controller.noticeWidth - gap
                let badgeSize = CGSize(width: width, height: min(badgeHeight, width))
                noticeBadge(notice, showsSummary: showsSummary, size: badgeSize, rowHeight: rowHeight)
                    .frame(width: controller.noticeWidth, alignment: .trailing)
                    .opacity(isLeaving ? 0 : 1)
                    .animation(.easeOut(duration: controller.noticeExitDuration), value: isLeaving)
                    .allowsHitTesting(!isLeaving)
                    .id(notice.badgeID + (showsSummary ? ":summary" : ""))
                    .padding(.top, controller.isExpanded ? controller.cameraInset + 8 : 0)
            }
        }
        .padding(.bottom, controller.petBottomSpace)
        .padding(.trailing, controller.petWidth)
        .overlay(alignment: .topTrailing) {
            if controller.petWidth > NotchController.noticeGap, !controller.isResizingForToggle,
               let pet = controller.selectedPet {
                let rowHeight = controller.isExpanded ? controller.expandedNoticeRowHeight
                    : (controller.showsStatusSummary ? controller.compactStatusBaseHeight
                       : controller.shapeSize.height - controller.noticeBannerSpace - controller.petBottomSpace)
                let badge = NotchPetBadge(controller: controller, status: controller.systemStatus,
                                          diameter: controller.petDiameter, theme: controller.backgroundTheme, pet: pet)
                if controller.isExpanded {
                    // Expanded, the larger pet sits level with the middle of the panel's body.
                    badge
                        .frame(width: controller.petWidth, alignment: .trailing)
                        .frame(maxHeight: .infinity)
                        .padding(.top, controller.cameraInset)
                } else {
                    badge
                        .frame(width: controller.petWidth, height: max(rowHeight, controller.petDiameter), alignment: .trailing)
                }
            }
        }
        // Files dropped anywhere on the panel, collapsed or open, go on the shelf.
        .onDrop(of: FileDrop.types, isTargeted: Binding(get: { controller.isFileDragOver },
                                                         set: controller.fileDragChanged)) { providers in
            FileDrop.load(providers, then: controller.receiveDroppedFiles)
            return true
        }
        .contextMenu {
            Button(language.text("設定⋯"), action: controller.showSettings)
            Button(language.text("結束 Boughmate")) { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.allowsPanelMotion, controller.motion != .off)
    }

    /// The banner style after the motion settings: no motion shows it still, Reduce Motion fades it.
    private var noticeStyle: NoticeStyle {
        guard controller.motion != .off, controller.noticeStyle != .still else { return .still }
        return reduceMotion ? .fade : controller.noticeStyle
    }

    private func noticeBadge(_ notice: NotchNotice, showsSummary: Bool, size: CGSize, rowHeight: CGFloat) -> some View {
        let title = noticeTitle(notice)
        return Button(action: controller.openNotice) {
            Group {
                if showsSummary {
                    ViewThatFits(in: .horizontal) {
                        TimelineView(.periodic(from: notice.date, by: 1)) { context in
                            Text(noticeSummary(title, received: notice.date, now: context.date) + waitingSuffix)
                                .fixedSize()
                                .padding(.horizontal, 8)
                        }
                        noticeEnvelope(height: size.height)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size.width, height: size.height)
                    .background(.black, in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.16)).allowsHitTesting(false) }
                } else {
                    noticeEnvelope(height: size.height)
                        .frame(width: size.width, height: size.height)
                }
            }
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(language.text(showsSummary ? "收回通知" : "查看通知"))
        .accessibilityHint(language.text(showsSummary ? "收回通知" : "查看摘要並標記已讀"))
        .accessibilityLabel(controller.notices.visible == nil
                            ? language.format("查看未讀通知 · %@", title)
                            : title)
        .accessibilityValue(waitingDescription ?? "")
        .environment(\.locale, language.locale)
    }

    private func noticeEnvelope(height: CGFloat) -> some View {
        Image(systemName: "envelope.fill")
            .font(.system(size: min(18, height * 0.48), weight: .semibold))
            .foregroundStyle(.white)
            .overlay(alignment: .topTrailing) {
                if controller.notices.waiting.count > 0 {
                    // A dot says more notices wait behind this one; the banner gives the count.
                    Circle().fill(noticeTint(.approval))
                        .frame(width: max(4, height * 0.18), height: max(4, height * 0.18))
                        .offset(x: height * 0.12, y: -height * 0.06)
                }
            }
            .accessibilityHidden(true)
    }

    /// The notice's title with its project, as read aloud and in the summary.
    private func noticeTitle(_ notice: NotchNotice) -> String {
        [notice.title(in: language), notice.project].compactMap { $0 }.joined(separator: " · ")
    }

    private var waitingSuffix: String {
        let count = controller.notices.waiting.count
        return count > 0 ? " · +\(count)" : ""
    }

    private var waitingDescription: String? {
        let count = controller.notices.waiting.count
        return count > 0 ? language.format("還有 %@ 則通知", "\(count)") : nil
    }

    private func noticeSummary(_ title: String, received: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        return title + " · " + formatter.localizedString(for: received, relativeTo: now)
    }

    private static func noticeStatus(_ kind: NotchNotice.Kind) -> String {
        switch kind {
        case .reply: "已回覆"
        case .approval: "等待批准"
        case .quotaReset: "額度已重設"
        }
    }

    private static func noticeSymbol(_ kind: NotchNotice.Kind) -> String {
        switch kind {
        case .approval: "exclamationmark"
        case .reply: "checkmark"
        case .quotaReset: "arrow.clockwise"
        }
    }

    private func noticeTint(_ kind: NotchNotice.Kind) -> Color {
        kind == .approval ? Color(red: 1, green: 0.84, blue: 0.3) : Color(red: 0.54, green: 0.92, blue: 0.72)
    }

    /// Each agent keeps its own colour; the status dot carries approval versus reply.
    private func sourceTint(_ source: NotchNotice.Source) -> Color {
        switch source {
        case .codex: Color(red: 0.62, green: 0.74, blue: 1)
        case .claude: Color(red: 0.89, green: 0.52, blue: 0.38)
        }
    }

    private func noticeRow(_ notice: NotchNotice, tint: Color, status: Color, scale: CGFloat,
                           showsTime: Bool) -> some View {
        HStack(spacing: 8 * scale) {
            Image(systemName: notice.source.icon)
                .font(.system(size: 11 * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24 * scale, height: 24 * scale)
                .background(tint.opacity(0.18), in: Circle())
            (Text(verbatim: notice.source.name)
                .font(.system(size: 12 * scale, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            + Text(verbatim: " " + language.text(Self.noticeStatus(notice.kind)))
                .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                .foregroundStyle(.white))
                .layoutPriority(2)
            if let project = notice.project {
                // Once the time has gone, the project gives way before the title.
                Text(verbatim: project)
                    .font(.system(size: 11 * scale, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                    .truncationMode(.middle)
                    .help(project)
            }
            Spacer(minLength: 6 * scale)
            if controller.notices.waiting.count > 0 {
                Text(verbatim: "+\(controller.notices.waiting.count)")
                    .font(.system(size: 9 * scale, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 5 * scale)
                    .frame(height: 15 * scale)
                    .background(.white.opacity(0.14), in: Capsule())
                    .layoutPriority(1)
            }
            if showsTime {
                TimelineView(.periodic(from: notice.date, by: 15)) { context in
                    Text(verbatim: relativeTime(notice.date, now: context.date))
                        .font(.system(size: 10 * scale, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            Image(systemName: Self.noticeSymbol(notice.kind))
                .font(.system(size: 9 * scale, weight: .black))
                .foregroundStyle(.black)
                .frame(width: 18 * scale, height: 18 * scale)
                .background(status.gradient, in: Circle())
        }
        .lineLimit(1)
    }

    private func noticeBanner(_ notice: NotchNotice) -> some View {
        let tint = sourceTint(notice.source)
        let status = noticeTint(notice.kind)
        let height = controller.noticeBannerHeight
        let scale = controller.noticeBannerScale
        let app = AgentApp.running(notice.appID)
        return HStack(spacing: 6 * scale) {
            Button(action: controller.dismissNotice) {
                // The time gives way before the project, which tells agents in several folders apart.
                ViewThatFits(in: .horizontal) {
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: true)
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: false)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(language.text("收回通知"))
            .accessibilityLabel(noticeTitle(notice))
            .accessibilityValue(waitingDescription ?? "")
            .accessibilityHint(language.text("收回通知"))
            if let app {
                agentAppButton(app, size: 22 * scale) {
                    controller.switchToAgent(appID: notice.appID, dismissing: notice)
                }
            }
        }
        .padding(.leading, 5 * scale)
        .padding(.trailing, (app == nil ? 8 : 5) * scale)
        .frame(width: min(controller.noticeBannerWidth,
                          max(0, controller.shapeSize.width - controller.compactDiscSpace)), height: height)
        .background(.black, in: Capsule())
        .overlay {
            Capsule().strokeBorder(
                LinearGradient(colors: [tint.opacity(0.9), status.opacity(0.7)], startPoint: .leading, endPoint: .trailing),
                lineWidth: 1.2 * max(1, scale))
            .allowsHitTesting(false)
        }
        .shadow(color: tint.opacity(0.35), radius: 6 * scale, y: 1)
        .contentShape(Capsule())
        .environment(\.locale, language.locale)
    }

    private func approvalHeader(_ notice: NotchNotice, _ pending: PendingApproval, spellsOutCountdown: Bool) -> some View {
        let tint = sourceTint(notice.source)
        let scale = controller.approvalCardScale
        return HStack(spacing: 7 * scale) {
            Image(systemName: notice.source.icon)
                .font(.system(size: 10 * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20 * scale, height: 20 * scale)
                .background(tint.opacity(0.18), in: Circle())
            (Text(verbatim: notice.source.name)
                .font(.system(size: 12 * scale, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            + Text(verbatim: " " + language.text("等待批准"))
                .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                .foregroundStyle(.white))
                .layoutPriority(2)
            if let project = notice.project {
                Text(verbatim: project)
                    .font(.system(size: 11 * scale, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                    .truncationMode(.middle)
                    .help(project)
            }
            Spacer(minLength: 4 * scale)
            if pending.handsOver {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = max(0, Int(pending.deadline.timeIntervalSince(context.date).rounded(.up)))
                    let sentence = language.format("%@ 秒後交回終端機", "\(seconds)")
                    Text(verbatim: spellsOutCountdown ? sentence : language.format("%@ 秒", "\(seconds)"))
                        .font(.system(size: 10 * scale, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                        .help(sentence)
                        .accessibilityLabel(Text(verbatim: sentence))
                }
                .layoutPriority(1)
            }
        }
    }

    /// A request the notch can answer: who asks, what the call will do, and Allow or Deny. The
    /// agent's app, or a plain button without one, hands the request back to the agent's window.
    private func approvalCard(_ notice: NotchNotice, _ pending: PendingApproval) -> some View {
        let tint = sourceTint(notice.source)
        let scale = controller.approvalCardScale
        let app = AgentApp.running(notice.appID)
        let request = pending.request
        let summary = request.summary.isEmpty ? (request.detail ?? "") : request.summary
        return VStack(alignment: .leading, spacing: 6 * scale) {
            // Which project asks matters more than the countdown's wording, so that gives way first.
            ViewThatFits(in: .horizontal) {
                approvalHeader(notice, pending, spellsOutCountdown: true)
                approvalHeader(notice, pending, spellsOutCountdown: false)
            }
            .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 6 * scale) {
                Text(verbatim: request.tool)
                    .font(.system(size: 10 * scale, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .padding(.horizontal, 5 * scale)
                    .padding(.vertical, 1 * scale)
                    .background(tint.opacity(0.16), in: Capsule())
                    .fixedSize()
                Text(verbatim: summary)
                    .font(.system(size: 11 * scale, weight: .regular, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(request.detail.map { $0 + "\n\n" + summary } ?? summary)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: request.tool + ": " + summary))
            HStack(spacing: 6 * scale) {
                if let app {
                    agentAppButton(app, size: 20 * scale) { controller.answerApprovalInAgent(notice) }
                } else {
                    approvalButton("交回終端機", symbol: "terminal", filled: false, scale: scale) {
                        controller.answerApprovalInAgent(notice)
                    }
                }
                Spacer(minLength: 4 * scale)
                approvalButton("拒絕", symbol: "xmark", filled: false, scale: scale) {
                    controller.answerApprovalFromCard(notice, allow: false)
                }
                approvalButton("允許", symbol: "checkmark", filled: true, scale: scale) {
                    controller.answerApprovalFromCard(notice, allow: true)
                }
            }
        }
        .padding(.horizontal, 10 * scale)
        .padding(.vertical, 8 * scale)
        .frame(width: min(controller.approvalCardWidth,
                          max(0, controller.shapeSize.width - controller.compactDiscSpace)),
               height: controller.approvalCardHeight)
        .background(.black, in: RoundedRectangle(cornerRadius: 16 * scale, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16 * scale, style: .continuous).strokeBorder(
                LinearGradient(colors: [tint.opacity(0.9), noticeTint(.approval).opacity(0.7)],
                               startPoint: .leading, endPoint: .trailing),
                lineWidth: 1.2 * max(1, scale))
            .allowsHitTesting(false)
        }
        .shadow(color: tint.opacity(0.35), radius: 6 * scale, y: 1)
        .environment(\.locale, language.locale)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(noticeTitle(notice))
    }

    /// A word on a capsule, or only its symbol when the card is narrow.
    private func approvalButton(_ title: String, symbol: String, filled: Bool, scale: CGFloat,
                                action: @escaping () -> Void) -> some View {
        let allow = Color(red: 0.54, green: 0.92, blue: 0.72)
        return Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Label(language.text(title), systemImage: symbol)
                Image(systemName: symbol)
            }
            .font(.system(size: 11 * scale, weight: .bold, design: .rounded))
            .foregroundStyle(filled ? AnyShapeStyle(.black) : AnyShapeStyle(.white))
            .lineLimit(1)
            .padding(.horizontal, 10 * scale)
            .frame(height: 22 * scale)
            .background(filled ? AnyShapeStyle(allow.gradient) : AnyShapeStyle(.white.opacity(0.14)), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverHighlight(Capsule())
        .help(language.text(title))
        .accessibilityLabel(language.text(title))
    }

    /// The app the agent runs in, by its own icon, so one click goes back to answer it.
    private func agentAppButton(_ app: NSRunningApplication, size: CGFloat, action: @escaping () -> Void) -> some View {
        let name = app.localizedName ?? app.bundleIdentifier ?? ""
        return Button(action: action) {
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "macwindow").resizable().scaledToFit().padding(size * 0.2)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(language.format("切換到 %@", name))
        .accessibilityLabel(language.format("切換到 %@", name))
    }

    /// A meeting about to start, drawn like an agent's notice: its calendar's colour, the title,
    /// the time left and its start, and a join button when it has a link. A click elsewhere puts
    /// it away; the badge beside the bar stays.
    private func meetingBanner(_ event: CalendarEvent) -> some View {
        let tint = NotchCalendarView.tint
        let scale = controller.noticeBannerScale
        let title = CalendarText.title(event, language: language)
        return TimelineView(.everyMinute) { context in
            let now = max(context.date, .now)
            let headline = CalendarText.headline(event, now: now, language: language)
            HStack(spacing: 8 * scale) {
                Image(systemName: "calendar")
                    .font(.system(size: 11 * scale, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 24 * scale, height: 24 * scale)
                    .background(tint.opacity(0.18), in: Circle())
                    .overlay(alignment: .topTrailing) {
                        Circle().fill(event.color).frame(width: 6 * scale, height: 6 * scale)
                    }
                Text(verbatim: title)
                    .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .help(title)
                Spacer(minLength: 6 * scale)
                // The time left gives way last; the start time goes first when the banner is narrow.
                Text(verbatim: headline)
                    .font(.system(size: 11 * scale, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
                    .layoutPriority(2)
                Text(verbatim: CalendarText.time(event.start, language: language))
                    .font(.system(size: 10 * scale, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))
                    .layoutPriority(1)
                if let meeting = event.meeting {
                    Button { controller.joinMeetingFromBanner(meeting) } label: {
                        Image(systemName: "video.fill")
                            .font(.system(size: 9 * scale, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 22 * scale, height: 22 * scale)
                            .background(tint.gradient, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(language.format("用 %@ 加入會議", meeting.provider))
                    .accessibilityLabel(language.format("用 %@ 加入會議", meeting.provider))
                    .layoutPriority(3)
                }
            }
            .padding(.trailing, (event.meeting == nil ? 10 : 4) * scale)
            .modifier(eventCapsule(edge: event.color, tint: tint, dismiss: controller.dismissMeetingBanner))
            .accessibilityLabel(title)
            .accessibilityValue(headline)
        }
        .environment(\.locale, language.locale)
    }

    /// Time is up: what ended and how long it ran, with a button for what comes next.
    private func timerBanner(_ timer: CountdownTimer) -> some View {
        let tint = timer.focus?.isBreak == true ? NotchTimerView.breakTint : NotchTimerView.tint
        let scale = controller.noticeBannerScale
        let title = NotchTimerView.endedTitle(timer, language: language)
        let length = CountdownTimer.clock(timer.duration)
        let next = timer.focus.map { NotchTimerView.nextTitle($0, language: language) } ?? language.text("再一次")
        return HStack(spacing: 8 * scale) {
            Image(systemName: "bell.fill")
                .font(.system(size: 11 * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24 * scale, height: 24 * scale)
                .background(tint.opacity(0.18), in: Circle())
            Text(verbatim: title)
                .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .layoutPriority(2)
            Spacer(minLength: 6 * scale)
            Text(verbatim: length)
                .font(.system(size: 11 * scale, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
                .layoutPriority(1)
            Button {
                if timer.focus == nil { controller.countdown.start() } else { controller.countdown.advance() }
            } label: {
                Image(systemName: timer.focus.map(NotchTimerView.nextIcon) ?? "arrow.counterclockwise")
                    .font(.system(size: 9 * scale, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 22 * scale, height: 22 * scale)
                    .background(tint.gradient, in: Circle())
            }
            .buttonStyle(.plain)
            .help(next)
            .accessibilityLabel(next)
            .layoutPriority(3)
        }
        .padding(.trailing, 4 * scale)
        .modifier(eventCapsule(edge: tint, tint: tint, dismiss: controller.dismissTimerBanner))
        .accessibilityLabel(title)
        .accessibilityValue(length)
    }

    private func eventCapsule(edge: Color, tint: Color, dismiss: @escaping () -> Void) -> EventCapsule {
        EventCapsule(size: CGSize(width: min(controller.noticeBannerWidth,
                                             max(0, controller.shapeSize.width - controller.compactDiscSpace)),
                                  height: controller.noticeBannerHeight),
                     scale: controller.noticeBannerScale, edge: edge, tint: tint,
                     dismissTitle: language.text("收回通知"), dismiss: dismiss)
    }

    private func relativeTime(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }

    @ViewBuilder
    private var expandedPage: some View {
        switch controller.selectedTab {
        case .home:
            NotchHomeView(controller: controller, status: controller.systemStatus)
        case .appManager:
            appManager
        case .status:
            NotchStatusView(status: controller.systemStatus, fanControl: controller.fanControl, language: controller.settingsLanguage)
        case .aiUsage:
            NotchAIUsageView(controller: controller)
        case .timer:
            NotchTimerView(controller: controller)
        case .calendar:
            NotchCalendarView(controller: controller)
        case .keepAwake:
            NotchKeepAwakeView(keepAwake: controller.keepAwake, language: controller.settingsLanguage)
        case .shelf:
            NotchShelfView(shelf: controller.shelf, language: controller.settingsLanguage,
                           isTargeted: controller.isFileDragOver)
        case .mirror:
            NotchMirrorView(mirror: controller.mirror, language: controller.settingsLanguage)
        case .music:
            if controller.lyrics.track == nil {
                idleMusicView
            } else {
                lyricsContent
            }
        }
    }

    /// Every tab shows its icon; only the selected tab adds its label, and only when it fits.
    /// The label never spreads to the other tabs, so the selector keeps one shape across pages.
    /// The label slot is as wide as the longest label, so switching tabs never resizes the selector.
    private func tabSelector(labelsSelected: Bool) -> some View {
        let tabs = controller.selectorTabs
        return HStack(spacing: 2) {
            ForEach(tabs, id: \.self) { tab in
                let selected = controller.selectedTab == tab
                let showsLabel = labelsSelected && selected
                Button {
                    controller.selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .frame(width: 14)
                        if showsLabel {
                            ZStack {
                                ForEach(tabs, id: \.self) { other in
                                    tabLabel(other).hidden()
                                }
                                tabLabel(tab)
                            }
                            .accessibilityHidden(true)
                        }
                    }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? .white : .white.opacity(0.68))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .hoverHighlight(Capsule(), resting: selected ? 0.15 : 0, hover: 0.08, isActive: !selected)
                }
                .buttonStyle(.plain)
                .help(language.text(tab.title))
                .accessibilityLabel(language.text(tab.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.07), in: Capsule())
    }

    private func tabLabel(_ tab: NotchTab) -> some View {
        Text(tab == .appManager ? language.text("總管") : language.text(tab.title))
            .lineLimit(1)
    }

    /// Traditional Chinese leaves a space before a name that starts in Latin letters, as in 釘選 AI 額度.
    private func pinName(_ app: NotchTab) -> String {
        let name = language.text(app.title)
        guard language == .traditionalChinese, name.first?.isASCII == true, name.first?.isLetter == true else { return name }
        return " " + name
    }

    private var appManager: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.appTileWidth), spacing: Self.appTileSpacing),
                                 count: Self.appManagerColumns),
                  alignment: .leading, spacing: Self.appTileSpacing) {
            ForEach(NotchTab.apps, id: \.self) { app in
                let pinned = controller.pinnedApps.contains(app)
                let pinLabel = language.format(pinned ? "取消釘選%@" : "釘選%@", pinName(app))
                let tint = pageTint(app)
                let tile = RoundedRectangle(cornerRadius: 18)
                ZStack(alignment: .topTrailing) {
                    Button {
                        controller.selectedTab = app
                    } label: {
                        VStack(spacing: 7) {
                            Image(systemName: app.icon)
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(tint)
                                .accessibilityHidden(true)
                            Text(language.text(app.title))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                        }
                        .frame(width: Self.appTileWidth, height: Self.appTileHeight)
                        .hoverHighlight(tile, tint: tint, resting: 0.09, hover: 0.08)
                        .overlay { tile.strokeBorder(tint.opacity(0.18)).allowsHitTesting(false) }
                    }
                    .help(language.text(app.title))
                    Button {
                        controller.togglePinnedApp(app)
                    } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(pinned ? tint : .white.opacity(0.55))
                            .frame(width: 24, height: 24)
                            .hoverHighlight(Circle())
                    }
                    .help(pinLabel)
                    .accessibilityLabel(pinLabel)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .foregroundStyle(.white)
        .frame(height: Self.appManagerHeight, alignment: .top)
    }

    private var idleMusicView: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform").foregroundStyle(accent)
            Text(language.text(controller.lyrics.connection.title))
                .font(.system(size: 14, weight: .medium))
            Spacer()
            if controller.lyrics.connection.canReconnect {
                Button(language.text("重新偵測"), action: controller.reconnectPlayback)
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
            }
            Button(action: controller.showMusicSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 32, height: 32)
                    .hoverHighlight(Circle())
            }
            .buttonStyle(.plain)
            .help(language.text("設定"))
            .accessibilityLabel(language.text("設定"))
        }
        .padding(.horizontal, 20)
        .frame(height: Self.idleMusicHeight - 16)
        .padding(.bottom, 16)
        .foregroundStyle(.white)
    }

    private var lyricsContent: some View {
        let playback = controller.lyrics
        return SteadyTimeline(every: 0.25, paused: playback.track?.playing != true || !controller.isPanelInSight) { date in
            let position = playback.position(at: date)
            let line = playback.lyrics?.line(at: position)
            VStack(alignment: .leading, spacing: Self.playbackSpacing) {
                trackHeader(title: playback.track?.title ?? "",
                            subtitle: playback.track?.artist ?? "",
                            artwork: playback.artwork)
                    .allowsHitTesting(false)
                if let duration = playback.track?.duration, duration > 0 {
                    if controller.lyricsEnabled {
                        AnimatedLyricLine(
                            line: playback.lyrics != nil ? line : playback.lyricsMessage.map(language.text),
                            style: playback.lyrics != nil ? controller.lyricTransition : .off,
                            height: Self.lyricHeight,
                            alignment: .leading
                        )
                        .foregroundStyle(playback.lyrics != nil ? .white : .secondary)
                        .font(.system(size: 16, weight: .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.leading, artworkWidth + artworkSpacing)
                        .allowsHitTesting(false)
                    }
                    PlaybackProgress(playback: playback, accent: accent, position: position, duration: duration, language: language)
                }
                if playback.track?.title?.isEmpty == false {
                    PlaybackControls(playback: playback, accent: accent, isPlaying: playback.track?.playing == true, language: language)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .frame(height: Self.playbackHeight(showsLyrics: controller.lyricsEnabled) - 16, alignment: .top)
            .padding(.bottom, 16)
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var compactContent: some View {
        if controller.showsStatusSummary {
            // Redraws only when a Claude Code window resets, so an expired reading leaves on time.
            TimelineView(.explicit(controller.compactAIResetDates)) { context in
                var readings = controller.compactAIReadings
                // The schedule only triggers the redraw: before its first entry SwiftUI may report
                // a future date, which would drop a window that has not reset yet.
                let _ = readings.now = min(context.date, .now)
                CompactStatusPreview(status: controller.systemStatus,
                                     layout: controller.compactStatusLayout,
                                     cameraInset: controller.cameraInset,
                                     rowHeight: controller.compactStatusHeight,
                                     showsSupplemental: controller.showsSupplementalStatus,
                                     supplementalAnimation: tabMotion == nil ? nil : .easeOut(duration: 0.12),
                                     aiReadings: readings,
                                     language: controller.settingsLanguage)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .task(id: controller.compactCodexRefreshInterval) {
                    if controller.compactCodexRefreshInterval != nil { await controller.monitorCodexUsage() }
                }
                .task(id: controller.displayedCompactMetrics.contains(.claude)) {
                    if controller.displayedCompactMetrics.contains(.claude) { controller.reloadClaudeUsage() }
                }
        } else {
            Group {
                if controller.showsCompactMusicBesideCamera {
                    compactMusicBesideCamera
                } else {
                    compactPlayback
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .allowsHitTesting(false)
        }
    }

    private var compactMusicBesideCamera: some View {
        GeometryReader { geometry in
            let sideWidth = max(0, (geometry.size.width - controller.cameraWidth) / 2)
            HStack(spacing: 0) {
                Color.clear.frame(width: sideWidth)
                    .accessibilityHidden(true)
                Color.clear.frame(width: controller.cameraWidth)
                    .accessibilityHidden(true)
                compactText
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .padding(.horizontal, 8)
                    .frame(width: sideWidth)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var compactPlayback: some View {
        compactText
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, controller.cameraInset)
    }

    @ViewBuilder
    private var compactText: some View {
        let playback = controller.lyrics
        if controller.compactLyricsPlacement == .inNotch,
           controller.compactMusicPreview == .lyrics, let lyrics = playback.lyrics {
            SteadyTimeline(every: 0.25, paused: playback.track?.playing != true || !controller.isPanelInSight) { date in
                AnimatedLyricLine(line: lyrics.line(at: playback.position(at: date)) ?? playback.track?.title,
                                  style: controller.lyricTransition, height: 26)
                    .lineLimit(1)
            }
        } else if let title = playback.track?.title {
            Text(verbatim: title).lineLimit(1)
        }
    }

    private func compactDisc(_ playback: LyricsPlayback, size: CGFloat) -> some View {
        let isPlaying = playback.track?.playing == true
        let rotates = isPlaying && !reduceMotion && controller.motion != .off
        let artwork = playback.artwork
        let scale = size / NotchController.compactDiscSize
        // The picture is drawn again only when the artwork or the accent changes.
        let key: [AnyHashable] = [artwork.map(ObjectIdentifier.init), String(describing: accent)]
        return SpinningDisc(key: key, spins: rotates) {
            discArtwork(artwork).scaleEffect(scale)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func discArtwork(_ artwork: NSImage?) -> some View {
        ZStack {
            if let artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
                    .frame(width: NotchController.compactDiscSize, height: NotchController.compactDiscSize)
            } else {
                Circle().fill(accent.opacity(0.3))
                Image(systemName: "waveform")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)
            }
            Circle().strokeBorder(.white.opacity(0.32), lineWidth: 0.75)
            Circle().fill(.black)
                .overlay { Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.75) }
                .frame(width: 6, height: 6)
        }
        .frame(width: NotchController.compactDiscSize, height: NotchController.compactDiscSize)
        .clipShape(Circle())
    }

    private func trackHeader(title: String, subtitle: String, artwork: NSImage? = nil) -> some View {
        HStack(spacing: artworkSpacing) {
            Group {
                if let artwork {
                    Image(nsImage: artwork).resizable().scaledToFill()
                } else {
                    ZStack {
                        accent.opacity(0.13)
                        Image(systemName: "waveform")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(accent)
                    }
                }
            }
            .frame(width: artworkWidth, height: artworkWidth)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(2)
            }
        }
    }
}

struct PlaybackControls: View {
    let playback: LyricsPlayback
    let accent: Color
    let isPlaying: Bool
    var buttonHeight: CGFloat = 32
    var language: SettingsLanguage = .traditionalChinese

    var body: some View {
        HStack(spacing: 5) {
            playbackButton("上一首", icon: "backward.end.fill", command: .previous)
            playbackButton(isPlaying ? "暫停" : "播放",
                           icon: isPlaying ? "pause.fill" : "play.fill", command: .toggle, isPrimary: true)
            playbackButton("下一首", icon: "forward.end.fill", command: .next)
        }
        .frame(maxWidth: .infinity)
    }

    private func playbackButton(_ label: String, icon: String, command: PlaybackCommand, isPrimary: Bool = false) -> some View {
        Button {
            playback.send(command)
        } label: {
            Image(systemName: icon)
                .font(.system(size: isPrimary ? 15 : 13, weight: .semibold))
                .foregroundStyle(isPrimary ? accent : .white.opacity(0.8))
                .frame(width: isPrimary ? buttonHeight + 12 : buttonHeight + 6, height: buttonHeight)
                .hoverHighlight(Capsule(), tint: isPrimary ? accent : .white, resting: isPrimary ? 0.16 : 0, hover: 0.1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.text(label))
        .help(language.text(label))
    }
}

struct PlaybackProgress: View {
    let playback: LyricsPlayback
    let accent: Color
    let position: Double
    let duration: Double
    var showsTimes = true
    var trackHeight: CGFloat = 22
    var language: SettingsLanguage = .traditionalChinese
    @GestureState private var scrubPosition: Double?

    var body: some View {
        let shownPosition = scrubPosition ?? position
        let elapsed = Duration.seconds(shownPosition.rounded(.down)).formatted(.time(pattern: .minuteSecond))
        let remaining = Duration.seconds(max(0, duration - shownPosition).rounded(.up))
            .formatted(.time(pattern: .minuteSecond))
        return HStack(spacing: 9) {
            if showsTimes { Text(elapsed).fixedSize().frame(minWidth: 34, alignment: .leading) }
            GeometryReader { geometry in
                let width = geometry.size.width
                let fraction = min(1, max(0, shownPosition / duration))
                progressTicks(fraction: fraction)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($scrubPosition) { event, preview, _ in
                            preview = scrubTime(at: event.location.x, width: width, duration: duration)
                        }
                        .onEnded { event in
                            playback.seek(to: scrubTime(at: event.location.x, width: width, duration: duration))
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(language.text("播放進度"))
                .accessibilityValue(elapsed)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: playback.seek(to: position + 5)
                    case .decrement: playback.seek(to: position - 5)
                    @unknown default: break
                    }
                }
            }
            .frame(height: trackHeight)
            if showsTimes { Text("−" + remaining).fixedSize().frame(minWidth: 36, alignment: .trailing) }
        }
        .font(.system(size: 10, weight: .medium).monospacedDigit())
        .foregroundStyle(.white.opacity(0.66))
    }

    private func progressTicks(fraction: Double) -> some View {
        Canvas { context, size in
            guard size.width > 0 else { return }
            let count = max(1, Int(size.width / 6))
            let pitch = size.width / CGFloat(count)
            let current = min(count - 1, Int(fraction * Double(count)))
            for index in 0..<count {
                let x = (CGFloat(index) + 0.5) * pitch
                let height: CGFloat = index == current ? 12 : (index.isMultiple(of: 5) ? 7 : 4)
                let rect = CGRect(x: x - 1.4, y: (size.height - height) / 2, width: 2.8, height: height)
                let color = index <= current ? accent.opacity(index == current ? 1 : 0.72) : .white.opacity(0.22)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.4), with: .color(color))
            }
        }
    }

    private func scrubTime(at x: CGFloat, width: CGFloat, duration: Double) -> Double {
        guard width > 0 else { return 0 }
        return min(1, max(0, x / width)) * duration
    }
}

/// The capsule under the bar for a meeting or a finished timer. A click outside its button puts it away.
private struct EventCapsule: ViewModifier {
    let size: CGSize
    let scale: CGFloat
    let edge: Color
    let tint: Color
    let dismissTitle: String
    let dismiss: () -> Void

    func body(content: Content) -> some View {
        content
            .lineLimit(1)
            .padding(.leading, 5 * scale)
            .frame(width: size.width, height: size.height)
            .background(.black, in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(colors: [edge.opacity(0.9), tint.opacity(0.7)], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 1.2 * max(1, scale))
            }
            .shadow(color: tint.opacity(0.35), radius: 6 * scale, y: 1)
            .contentShape(Capsule())
            .onTapGesture(perform: dismiss)
            .help(dismissTitle)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: dismissTitle, dismiss)
    }
}
