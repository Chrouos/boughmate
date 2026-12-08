import AppKit
import SwiftUI

private struct NotchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

private struct NoticeMotion: ViewModifier {
    let animation: Animation?
    let usesReflection: Bool
    let badgeSize: CGSize
    let rowHeight: CGFloat
    let slides: Bool
    let isLeaving: Bool
    let exitDuration: TimeInterval

    private enum Phase { case hidden, peak, rest }
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias PhaseState = State<Phase>
    private typealias SweepState = State<CGFloat>
    @PhaseState private var phase = Phase.hidden
    @SweepState private var sweep: CGFloat = -1

    func body(content: Content) -> some View {
        let allowsPulse = usesReflection && slides && animation != nil
        let isVisible = !isLeaving && (phase != .hidden || animation == nil)
        // Grow uniformly as far as the row allows so the badge never stretches or gets cut off.
        let peak = min(1.22, max(1.06, rowHeight / max(1, badgeSize.height)))
        let scale: CGFloat = switch (allowsPulse, isVisible ? phase : .hidden) {
        case (true, .hidden): 0.55
        case (true, .peak): peak
        default: 1
        }
        content
            .overlay(alignment: .trailing) {
                if allowsPulse {
                    LinearGradient(colors: [.clear, .white.opacity(0.7), .clear],
                                   startPoint: .bottomLeading, endPoint: .topTrailing)
                        .frame(width: badgeSize.width * 0.5, height: badgeSize.height)
                        .offset(x: sweep * badgeSize.width)
                        .frame(width: badgeSize.width, height: badgeSize.height)
                        .clipShape(Capsule())
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(scale, anchor: .trailing)
            .offset(x: isVisible || !slides || allowsPulse ? 0 : -14)
            .opacity(isVisible ? 1 : 0)
            .animation(.easeOut(duration: exitDuration), value: isLeaving)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .task {
                guard !isLeaving else { return }
                guard let animation else {
                    phase = .rest
                    return
                }
                // Install the hidden badge after AppKit gives the panel its new frame.
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
                guard !Task.isCancelled else { return }
                guard allowsPulse else {
                    withAnimation(animation) { phase = .rest }
                    return
                }
                // Pop past full size, then settle, while one reflection crosses the badge without stopping.
                withAnimation(.spring(response: 0.28, dampingFraction: 0.58)) { phase = .peak }
                withAnimation(.easeInOut(duration: 0.8).delay(0.05)) { sweep = 1.2 }
                do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { phase = .rest }
            }
    }
}

/// Drops the banner out of the notch with a slight overshoot, and lifts it back in when it leaves.
private struct NoticeDrop: ViewModifier {
    let animation: Animation?
    let slides: Bool
    let isLeaving: Bool
    let exitDuration: TimeInterval
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias DropState = State<Bool>
    @DropState private var hasEntered = false

    func body(content: Content) -> some View {
        let shown = !isLeaving && (hasEntered || animation == nil)
        content
            .scaleEffect(x: shown || !slides ? 1 : 0.6, y: shown || !slides ? 1 : 0.4, anchor: .top)
            .offset(y: shown || !slides ? 0 : -NotchController.noticeBannerHeight * 0.8)
            .opacity(shown ? 1 : 0)
            .animation(.easeIn(duration: exitDuration), value: isLeaving)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
            .task {
                guard let animation, !isLeaving else { return }
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
                withAnimation(slides ? .spring(response: 0.38, dampingFraction: 0.68) : animation) {
                    hasEntered = true
                }
            }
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
            TimelineView(.animation(minimumInterval: 0.25, paused: playback.track?.playing == false)) { context in
                AnimatedLyricLine(line: playback.lyrics?.line(at: playback.position(at: context.date)),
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
    static let headerHeight: CGFloat = 56
    static let appManagerWidth: CGFloat = 420
    static let appManagerHeight: CGFloat = 100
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
                            animateSnow: controller.motion != .off && !controller.isTucked)
                .overlay {
                    outline.fill(controller.playbackTheme.panelFill)
                        .opacity(controller.isExpanded && controller.selectedTab == .music ? 1 : 0)
                        .animation(tabMotion, value: controller.selectedTab)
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
                tabSelector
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
                                .background(.white.opacity(0.07), in: Circle())
                                .contentShape(Circle())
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
        .overlay(alignment: controller.resolvedCompactContent == .status ? .topLeading : .leading) {
            if controller.compactDiscSpace > 0 && !controller.isResizingForToggle {
                let diameter = controller.compactDiscDiameter
                Button(action: controller.toggle) {
                    compactDisc(controller.lyrics)
                        .scaleEffect(diameter / NotchController.compactDiscBackgroundSize)
                        .frame(width: diameter, height: diameter)
                        .background(.black, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.top, controller.resolvedCompactContent == .status
                         ? (controller.compactStatusBaseHeight - diameter) / 2
                         : 0)
                .accessibilityLabel(controller.lyrics.track?.playing == true ? language.text("播放中，展開 Boughmate") : language.text("已暫停，展開 Boughmate"))
            }
        }
        .onHover(perform: controller.hoverChanged)
        .padding(.horizontal, controller.noticeBannerInset)
        .padding(.bottom, controller.noticeBannerSpace)
        .overlay(alignment: .bottom) {
            if controller.noticeBannerSpace > 0, !controller.isResizingForToggle,
               let notice = controller.notices.visible ?? controller.closingNotice {
                noticeBanner(notice)
                    .modifier(NoticeDrop(animation: noticeMotion(usesReflection: false),
                                         slides: controller.noticeStyle == .glass && !reduceMotion,
                                         isLeaving: controller.closingNotice != nil,
                                         exitDuration: controller.noticeExitDuration))
                    .id("banner:" + notice.badgeID)
                    .padding(.leading, controller.compactDiscSpace)
            }
        }
        .padding(.trailing, controller.noticeWidth)
        .overlay(alignment: .topTrailing) {
            if controller.noticeWidth > 0, !controller.isResizingForToggle,
               let notice = controller.notices.visible ?? controller.notices.unread ?? controller.closingNotice {
                let isLeaving = controller.closingNotice != nil
                let showsSummary = controller.notices.isReviewing || isLeaving
                let slides = controller.noticeStyle == .glass && !reduceMotion
                let usesReflection = slides && controller.notices.visible != nil && !showsSummary
                let rowHeight = controller.isExpanded ? NotchController.expandedNoticeRowHeight
                    : (controller.resolvedCompactContent == .status ? controller.compactStatusBaseHeight : controller.shapeSize.height)
                let badgeHeight = min(rowHeight, controller.noticeBadgeSize.height)
                let gap = min(NotchController.noticeGap, max(0, controller.noticeWidth - badgeHeight))
                let width = controller.noticeWidth - gap
                let badgeSize = CGSize(width: width, height: min(badgeHeight, width))
                noticeBadge(notice, showsSummary: showsSummary, size: badgeSize, rowHeight: rowHeight)
                    .frame(width: controller.noticeWidth, alignment: .trailing)
                    .modifier(NoticeMotion(animation: noticeMotion(usesReflection: usesReflection),
                                           usesReflection: usesReflection, badgeSize: badgeSize, rowHeight: rowHeight,
                                           slides: slides,
                                           isLeaving: isLeaving, exitDuration: controller.noticeExitDuration))
                    .id(notice.badgeID + (showsSummary ? ":summary" : ""))
                    .padding(.top, controller.isExpanded ? controller.cameraInset + 8 : 0)
            }
        }
        .contextMenu {
            Button(language.text("設定⋯"), action: controller.showSettings)
            Button(language.text("結束 Boughmate")) { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func noticeMotion(usesReflection: Bool) -> Animation? {
        guard controller.motion != .off, controller.noticeStyle != .still else { return nil }
        if reduceMotion || controller.noticeStyle == .fade { return .easeOut(duration: 0.12) }
        if usesReflection { return .timingCurve(0.23, 1, 0.32, 1, duration: 0.25) }
        return .easeOut(duration: controller.motion.duration(expanding: true))
    }

    private func noticeBadge(_ notice: NotchNotice, showsSummary: Bool, size: CGSize, rowHeight: CGFloat) -> some View {
        let title = language.text(notice.title)
        return Button(action: controller.openNotice) {
            ViewThatFits(in: .horizontal) {
                if showsSummary {
                    TimelineView(.periodic(from: notice.date, by: 1)) { context in
                        Text(noticeSummary(title, received: notice.date, now: context.date))
                            .fixedSize()
                            .padding(.horizontal, 8)
                    }
                }
                noticeSourceIcon(notice, height: size.height, width: size.width)
            }
            // Black like the notch, outlined and lit in the status colour so it reads as a lit-up extension.
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
            .background {
                Capsule().fill(.black)
                    .overlay {
                        Capsule().fill(RadialGradient(colors: [sourceTint(notice.source).opacity(0.28), .clear],
                                                      center: .trailing, startRadius: 0, endRadius: size.width * 0.8))
                    }
            }
            .overlay {
                Capsule().strokeBorder(sourceTint(notice.source).opacity(0.85), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
            .clipShape(Capsule())
            .shadow(color: sourceTint(notice.source).opacity(0.5), radius: 4)
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityHint(language.text(showsSummary ? "收回通知" : "查看摘要並標記已讀"))
        .accessibilityLabel(controller.notices.visible == nil
                            ? language.text("查看未讀通知") + " · " + title
                            : title)
        .environment(\.locale, language.locale)
    }

    private func noticeSummary(_ title: String, received: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        return title + " · " + formatter.localizedString(for: received, relativeTo: now)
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

    private func noticeBanner(_ notice: NotchNotice) -> some View {
        let tint = sourceTint(notice.source)
        let status = noticeTint(notice.kind)
        let height = NotchController.noticeBannerHeight
        return Button(action: controller.dismissNotice) {
            HStack(spacing: 8) {
                Image(systemName: notice.source.icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 24, height: 24)
                    .background(tint.opacity(0.18), in: Circle())
                Text(verbatim: notice.source.name)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                + Text(verbatim: " " + language.text(notice.kind == .reply ? "已回覆" : "等待批准"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 6)
                TimelineView(.periodic(from: notice.date, by: 15)) { context in
                    Text(verbatim: relativeTime(notice.date, now: context.date))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
                Image(systemName: notice.kind == .approval ? "exclamationmark" : "checkmark")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(.black)
                    .frame(width: 18, height: 18)
                    .background(status.gradient, in: Circle())
            }
            .lineLimit(1)
            .padding(.leading, 5)
            .padding(.trailing, 8)
            .frame(width: min(NotchController.noticeBannerWidth,
                              max(0, controller.shapeSize.width - controller.compactDiscSpace)), height: height)
            .background(.black, in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(colors: [tint.opacity(0.9), status.opacity(0.7)], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 1.2)
            }
            .shadow(color: tint.opacity(0.35), radius: 6, y: 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(language.text("收回通知"))
        .accessibilityLabel(language.text(notice.title))
        .accessibilityHint(language.text("收回通知"))
        .environment(\.locale, language.locale)
    }

    private func relativeTime(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }

    // The source in white, the status as a lit dot: two separate signals that stay legible at every size.
    private func noticeSourceIcon(_ notice: NotchNotice, height: CGFloat, width: CGFloat) -> some View {
        let dot = height * 0.62
        return HStack(spacing: height * 0.2) {
            if width >= height + dot * 0.6 {
                Image(systemName: notice.source.icon)
                    .font(.system(size: height * 0.42, weight: .bold))
                    .foregroundStyle(sourceTint(notice.source))
            }
            Image(systemName: notice.kind == .approval ? "exclamationmark" : "checkmark")
                .font(.system(size: dot * 0.52, weight: .black))
                .foregroundStyle(.black)
                .frame(width: dot, height: dot)
                .background(noticeTint(notice.kind).gradient, in: Circle())
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var expandedPage: some View {
        switch controller.selectedTab {
        case .home:
            NotchHomeView(controller: controller, status: controller.systemStatus)
        case .appManager:
            appManager
        case .status:
            NotchStatusView(status: controller.systemStatus, language: controller.settingsLanguage)
        case .aiUsage:
            NotchAIUsageView(controller: controller)
        case .music:
            if controller.lyrics.track == nil {
                idleMusicView
            } else {
                lyricsContent
            }
        }
    }

    private var tabSelector: some View {
        HStack(spacing: 2) {
            ForEach([.home] + controller.pinnedApps + [.appManager], id: \.self) { tab in
                let selected = controller.selectedTab == tab
                Button {
                    controller.selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                        Text(tab == .appManager ? language.text("總管") : language.text(tab.rawValue))
                            .lineLimit(1)
                    }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? .white : .white.opacity(0.68))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(.white.opacity(selected ? 0.15 : 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(language.text(tab.rawValue))
                .accessibilityLabel(language.text(tab.rawValue))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.07), in: Capsule())
    }

    private var appManager: some View {
        HStack(spacing: 12) {
            ForEach(NotchTab.apps, id: \.self) { app in
                let pinned = controller.pinnedApps.contains(app)
                let pinLabel = language.text(pinned ? "取消釘選" : "釘選") + language.text(app.rawValue)
                let tint = switch app {
                case .music: accent
                case .aiUsage: NotchAIUsageView.tint
                default: Color(red: 0.51, green: 0.79, blue: 1)
                }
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
                            Text(language.text(app.rawValue))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                        }
                        .frame(maxWidth: 104)
                        .frame(height: 84)
                        .background(tint.opacity(0.09), in: tile)
                        .overlay { tile.strokeBorder(tint.opacity(0.18)).allowsHitTesting(false) }
                        .contentShape(tile)
                    }
                    .help(language.text(app.rawValue))
                    Button {
                        controller.togglePinnedApp(app)
                    } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(pinned ? tint : .white.opacity(0.55))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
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
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("設定"))
        }
        .padding(.horizontal, 20)
        .frame(height: Self.idleMusicHeight - 16)
        .padding(.bottom, 16)
        .foregroundStyle(.white)
    }

    private var lyricsContent: some View {
        let playback = controller.lyrics
        return TimelineView(.animation(minimumInterval: 0.25, paused: playback.track?.playing != true)) { context in
            let position = playback.position(at: context.date)
            let line = playback.lyrics?.line(at: position)
            VStack(alignment: .leading, spacing: Self.playbackSpacing) {
                trackHeader(title: playback.track?.title ?? "",
                            subtitle: playback.track?.artist ?? "",
                            artwork: playback.artwork)
                    .allowsHitTesting(false)
                if let duration = playback.track?.duration, duration > 0 {
                    if controller.lyricsEnabled {
                        AnimatedLyricLine(
                            line: playback.status == .ready ? line : playback.lyricsMessage.map(language.text),
                            style: playback.status == .ready ? controller.lyricTransition : .off,
                            height: Self.lyricHeight,
                            alignment: .leading
                        )
                        .foregroundStyle(playback.status == .ready ? .white : .secondary)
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
        if controller.resolvedCompactContent == .status {
            CompactStatusPreview(status: controller.systemStatus,
                                 layout: controller.compactStatusLayout,
                                 cameraInset: controller.cameraInset,
                                 rowHeight: controller.compactStatusHeight,
                                 showsSupplemental: controller.showsSupplementalStatus,
                                 supplementalAnimation: tabMotion == nil ? nil : .easeOut(duration: 0.12),
                                 language: controller.settingsLanguage)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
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
            TimelineView(.animation(minimumInterval: 0.25, paused: playback.track?.playing != true)) { context in
                AnimatedLyricLine(line: lyrics.line(at: playback.position(at: context.date)) ?? playback.track?.title,
                                  style: controller.lyricTransition, height: 26)
                    .lineLimit(1)
            }
        } else if let title = playback.track?.title {
            Text(verbatim: title).lineLimit(1)
        }
    }

    private func compactDisc(_ playback: LyricsPlayback) -> some View {
        let isPlaying = playback.track?.playing == true
        let rotates = isPlaying && !reduceMotion && controller.motion != .off
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !rotates)) { context in
            let position = playback.position(at: context.date)
            discArtwork(playback.artwork)
                .rotationEffect(.degrees(rotates ? position.truncatingRemainder(dividingBy: 9) * 40 : 0))
        }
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
                .background(isPrimary ? accent.opacity(0.16) : .clear, in: Capsule())
                .contentShape(Capsule())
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
            if showsTimes { Text(elapsed).frame(width: 34, alignment: .leading) }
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
            if showsTimes { Text("−" + remaining).frame(width: 36, alignment: .trailing) }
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
