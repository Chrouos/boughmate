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

    // Spelled out for the CI toolchain, like the other views with private state.
    init(controller: NotchController) { self.controller = controller }

    @Namespace private var tabHighlight
    private var tabMotion: Animation? {
        guard !reduceMotion else { return nil }
        let duration = controller.tabTransitionDuration
        return duration > 0 ? .easeInOut(duration: duration) : nil
    }

    private var language: SettingsLanguage { controller.settingsLanguage }

    private var accent: Color { controller.playbackTheme.accent }

    /// The pet, or the badge in its place, gave way to the menu bar icons.
    private var standsLeft: Bool { controller.companionSide == .left }

    private func pageTint(_ tab: NotchTab) -> Color {
        if controller.backgroundTheme.isNeutral { return accent }
        return switch tab {
        case .music: accent
        case .aiUsage: NotchAIUsageView.tint
        case .agents: NotchQuestView.tint
        case .timer: NotchTimerView.tint
        case .calendar: NotchCalendarView.tint
        case .keepAwake: CompactKeepAwakeButton.tint
        case .shelf: NotchShelfView.tint
        case .mirror: NotchMirrorView.tint
        case .devServers: NotchDevServersView.tint
        default: NotchStatusView.tint
        }
    }
    static let headerHeight: CGFloat = 56
    /// App Manager wraps its tiles into rows of this many, so each tile keeps its full size.
    static let appManagerColumns = 5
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

    /// The open panel's outline once its resize ends. Pages are laid out at this size from the
    /// start, so the animated window only uncovers them instead of laying them out again every frame.
    private var openSize: CGSize {
        CGSize(width: max(0, controller.shapeSize.width - controller.compactDiscSpace - 2 * controller.noticeBannerInset
                          - controller.noticeWidth - controller.petWidth),
               height: max(0, controller.shapeSize.height - controller.noticeBannerSpace))
    }

    var body: some View {
        let radius: CGFloat = 18
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
        Button {
            // While Home is edited, a click between the cards is a near miss, not a wish to close.
            if controller.isExpanded, controller.isEditingHome { return }
            // A click on the fight opens the quest it belongs to.
            if controller.showsCompactBattle, !controller.isExpanded { controller.open(.agents) } else { controller.toggle() }
        } label: {
            NotchBackground(theme: controller.backgroundTheme, outline: outline,
                            animateSnow: controller.motion != .off && controller.isPanelInSight)
                .overlay {
                    // Each app page washes the panel in its own colour; the layers cross-fade on tab changes.
                    ZStack {
                        ForEach(NotchTab.apps, id: \.self) { app in
                            // The panel's own clip rounds it. Filling the outline here would redraw every layer
                            // on the CPU at each step of a resize.
                            LinearGradient(colors: [pageTint(app).opacity(0.05), pageTint(app).opacity(0.2)],
                                           startPoint: .top, endPoint: .bottom)
                                .opacity(controller.isExpanded && controller.selectedTab == app
                                         && !controller.backgroundTheme.isNeutral ? 1 : 0)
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
                    .frame(width: openSize.width,
                           height: max(0, openSize.height - controller.cameraInset - Self.headerHeight), alignment: .top)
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
                    tabSelector(labelsSelected: false, padding: 6)
                    tabSelector(labelsSelected: false, padding: 4)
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
                        .buttonStyle(.press)
                        .help(language.text("設定"))
                        .accessibilityLabel(language.text("設定"))
                    }
                    .padding(.horizontal, 12)
                    .frame(width: openSize.width)
                    .padding(.top, controller.cameraInset + 8)
            }
        }
        .clipShape(outline)
        .padding(.leading, controller.leadingSpace)
        .overlay(alignment: controller.usesStatusRow ? .topLeading : .leading) {
            if controller.compactDiscSpace > 0 && !controller.isResizingForToggle {
                let diameter = controller.compactDiscDiameter
                // The record comes last so it keeps its place against the bar.
                HStack(spacing: controller.compactDiscGap) {
                    // First, so the others keep their places when it comes or goes.
                    if controller.showsCompactDevServers {
                        CompactDevServersButton(devServers: controller.devServers, language: language, diameter: diameter) {
                            controller.open(.devServers)
                        }
                    }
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
                    if controller.showsCompactAgentCircle {
                        CompactAgentButton(controller: controller, diameter: diameter) {
                            controller.open(.agents)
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
                .buttonStyle(.press)
                .padding(.top, controller.usesStatusRow
                         ? (controller.compactStatusBaseHeight - diameter) / 2
                         : 0)
            }
        }
        .onHover(perform: controller.hoverChanged)
        .padding(.horizontal, controller.noticeBannerInset)
        .padding(.bottom, controller.noticeBannerSpace)
        .overlay(alignment: .bottom) {
            // Meeting and timer banners show only while collapsed; expanded, the space is for an opened notice.
            if controller.noticeBannerSpace > 0, !controller.isResizingForToggle, !controller.isExpanded,
               let meeting = controller.meetingBanner {
                meetingBanner(meeting)
                    .modifier(NoticeDrop(style: noticeStyle, isLeaving: false,
                                         exitDuration: controller.noticeExitDuration,
                                         height: controller.noticeBannerHeight))
                    .id("meeting:" + meeting.id)
                    .padding(.leading, controller.leadingSpace)
            } else if controller.noticeBannerSpace > 0, !controller.isResizingForToggle, !controller.isExpanded,
                      controller.showsTimerBanner {
                timerBanner(controller.countdown.timer)
                    .modifier(NoticeDrop(style: noticeStyle, isLeaving: false,
                                         exitDuration: controller.noticeExitDuration,
                                         height: controller.noticeBannerHeight))
                    .id("timer")
                    .padding(.leading, controller.leadingSpace)
            } else if controller.noticeBannerSpace > 0, !controller.isResizingForToggle,
               let notice = controller.closingNotice ?? controller.notices.visible {
                let pending = controller.closingNotice == nil ? controller.visiblePendingApproval : nil
                Group {
                    if let pending {
                        ApprovalCard(controller: controller, notice: notice, pending: pending,
                                     maxWidth: max(0, controller.shapeSize.width - controller.leadingSpace))
                    } else {
                        noticeBanner(notice)
                    }
                }
                .modifier(NoticeDrop(style: noticeStyle,
                                     isLeaving: controller.closingNotice != nil,
                                     exitDuration: controller.noticeExitDuration,
                                     height: pending == nil ? controller.noticeBannerHeight : controller.approvalCardHeight))
                .id((pending == nil ? "banner:" : "approval:") + notice.badgeID)
                .padding(.leading, controller.leadingSpace)
            }
        }
        .padding(.trailing, standsLeft ? 0 : controller.noticeWidth)
        .overlay(alignment: standsLeft ? .topLeading : .topTrailing) {
            if controller.noticeWidth > 0, !controller.isResizingForToggle,
               let notice = controller.notices.current {
                let rowHeight = controller.isExpanded ? controller.expandedNoticeRowHeight
                    : (controller.usesStatusRow ? controller.compactStatusBaseHeight
                       : controller.shapeSize.height - controller.petBottomSpace)
                let badgeHeight = min(rowHeight, controller.noticeSize)
                let gap = min(NotchController.noticeGap, max(0, controller.noticeWidth - badgeHeight))
                let width = controller.noticeWidth - gap
                let badgeSize = CGSize(width: width, height: min(badgeHeight, width))
                noticeBadge(notice, size: badgeSize, rowHeight: rowHeight)
                    .frame(width: controller.noticeWidth, alignment: standsLeft ? .leading : .trailing)
                    .padding(.leading, standsLeft ? controller.compactDiscSpace : 0)
                    .id(notice.badgeID)
                    .padding(.top, controller.isExpanded ? controller.cameraInset + 8 : 0)
            }
        }
        .padding(.bottom, controller.petBottomSpace)
        .padding(.trailing, standsLeft ? 0 : controller.petWidth)
        .overlay(alignment: standsLeft ? .topLeading : .topTrailing) {
            if controller.petWidth > NotchController.noticeGap, !controller.isResizingForToggle,
               let pet = controller.selectedPet {
                let rowHeight = controller.isExpanded ? controller.expandedNoticeRowHeight
                    : (controller.usesStatusRow ? controller.compactStatusBaseHeight
                       : controller.shapeSize.height - controller.noticeBannerSpace - controller.petBottomSpace)
                let badge = NotchPetBadge(controller: controller, status: controller.systemStatus,
                                          diameter: controller.petDiameter, theme: controller.backgroundTheme, pet: pet)
                if controller.isExpanded {
                    // Expanded, the larger pet sits level with the middle of the panel's body.
                    badge
                        .frame(width: controller.petWidth, alignment: .trailing)
                        .frame(maxHeight: .infinity)
                        .padding(.top, controller.cameraInset)
                        .padding(.bottom, controller.noticeBannerSpace)
                } else {
                    badge
                        .frame(width: controller.petWidth, height: max(rowHeight, controller.petDiameter),
                               alignment: standsLeft ? .leading : .trailing)
                        // Between the circles and the bar, so it keeps its place when a circle comes or goes.
                        .padding(.leading, standsLeft ? controller.noticeBannerInset + controller.compactDiscSpace : 0)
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

    private func noticeBadge(_ notice: NotchNotice, size: CGSize, rowHeight: CGFloat) -> some View {
        let title = notice.fullTitle(in: language, form: controller.pendingApprovals[notice.sessionID]?.request.form)
        return Button(action: controller.openNotice) {
            noticeEnvelope(height: size.height)
                .frame(width: size.width, height: size.height)
                .frame(height: rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help(language.text("查看通知"))
        .accessibilityHint(language.text("查看摘要並標記已讀"))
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
                    Circle().fill(NotchNotice.Kind.approval.tint)
                        .frame(width: max(4, height * 0.18), height: max(4, height * 0.18))
                        .offset(x: height * 0.12, y: -height * 0.06)
                }
            }
            .accessibilityHidden(true)
    }

    /// The notice's title with its project, as read aloud and in the summary.
    private var waitingDescription: String? {
        WaitingNotices.description(controller.notices.waiting.count, in: language)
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

    private func noticeRow(_ notice: NotchNotice, tint: Color, status: Color, scale: CGFloat,
                           showsTime: Bool, showsParent: Bool = false) -> some View {
        HStack(spacing: 8 * scale) {
            Image(systemName: notice.source.icon)
                .font(.system(size: 11 * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24 * scale, height: 24 * scale)
                .background(tint.opacity(0.18), in: Circle())
            (Text(verbatim: notice.source.name)
                .font(.system(size: 12 * scale, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            + Text(verbatim: " " + language.text((notice.kind == .approval ? controller.pendingApprovals[notice.sessionID]?.request.form?.title : nil)
                                                 ?? Self.noticeStatus(notice.kind)))
                .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                .foregroundStyle(.white))
                .layoutPriority(2)
            // Once the time has gone, the folder gives way before the title.
            NoticeFolder(notice: notice, scale: scale, showsParent: showsParent)
            Spacer(minLength: 6 * scale)
            WaitingNotices(count: controller.notices.waiting.count, scale: scale)
                .layoutPriority(1)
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
        let tint = notice.source.tint
        let status = notice.kind.tint
        let height = controller.noticeBannerHeight
        let scale = controller.noticeBannerScale
        let app = AgentApp.running(notice.appID)
        return HStack(spacing: 6 * scale) {
            Button(action: controller.dismissNotice) {
                // The time gives way before the parent folder, and the folder's own name last,
                // since it tells agents in several folders apart.
                ViewThatFits(in: .horizontal) {
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: true, showsParent: true)
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: false, showsParent: true)
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: true)
                    noticeRow(notice, tint: tint, status: status, scale: scale, showsTime: false)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .help(language.text("收回通知"))
            .accessibilityLabel(notice.fullTitle(in: language, form: controller.pendingApprovals[notice.sessionID]?.request.form))
            .accessibilityValue(waitingDescription ?? "")
            .accessibilityHint(language.text("收回通知"))
            if let app {
                AgentAppButton(app: app, size: 22 * scale, language: language) {
                    controller.switchToAgent(appID: notice.appID, tty: notice.tty, dismissing: notice)
                }
            }
        }
        .padding(.leading, 5 * scale)
        .padding(.trailing, (app == nil ? 8 : 5) * scale)
        .frame(width: min(controller.noticeBannerWidth,
                          max(0, controller.shapeSize.width - controller.leadingSpace)), height: height)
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
                    .buttonStyle(.press)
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
            .buttonStyle(.press)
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
                                             max(0, controller.shapeSize.width - controller.leadingSpace)),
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
        case .agents:
            NotchQuestView(controller: controller)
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
        case .devServers:
            NotchDevServersView(devServers: controller.devServers, language: controller.settingsLanguage)
        case .music:
            if controller.lyrics.track == nil {
                idleMusicView
            } else {
                lyricsContent
            }
        }
    }

    /// With every app pinned the tabs also draw closer, to stay clear of Home's corner buttons.
    /// Every tab shows its icon; only the selected tab adds its label, and only when it fits.
    /// The label never spreads to the other tabs, so the selector keeps one shape across pages.
    /// The label slot is as wide as the longest label, so switching tabs never resizes the selector.
    private func tabSelector(labelsSelected: Bool, padding: CGFloat = 8) -> some View {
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
                        .padding(.horizontal, padding)
                        .frame(height: 28)
                        .background {
                            if selected {
                                // Each width of the selector keeps its own highlight.
                                Capsule().fill(.white.opacity(0.15))
                                    .matchedGeometryEffect(id: "\(labelsSelected) \(padding)", in: tabHighlight)
                            }
                        }
                        .hoverHighlight(Capsule(), hover: 0.08, isActive: !selected)
                }
                .buttonStyle(.press)
                .help(language.text(tab.title))
                .accessibilityLabel(language.text(tab.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(tabMotion == nil ? nil : SelectionMotion.slide, value: controller.selectedTab)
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
                .buttonStyle(.press)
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
                    .buttonStyle(.press)
                    .foregroundStyle(accent)
            }
            Button(action: controller.showMusicSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 32, height: 32)
                    .hoverHighlight(Circle())
            }
            .buttonStyle(.press)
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
        if controller.showsCompactBattle {
            CompactBattleView(controller: controller)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
        } else if controller.showsStatusSummary {
            // Redraws only when a Claude Code window resets, so an expired reading leaves on time.
            TimelineView(.moments(controller.compactAIResetDates)) { context in
                var readings = controller.compactAIReadings
                let _ = readings.now = max(context.date, .now)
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
        .buttonStyle(.press)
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
