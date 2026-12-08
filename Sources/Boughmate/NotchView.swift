import AppKit
import SwiftUI

private struct NotchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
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
    @Namespace private var tabSelection

    private var tabMotion: Animation? {
        guard !reduceMotion else { return nil }
        let duration = controller.tabTransitionDuration
        return duration > 0 ? .easeInOut(duration: duration) : nil
    }

    private var accent: Color { controller.playbackTheme.accent }
    static let headerHeight: CGFloat = 56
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
            outline.fill(.black)
                .overlay {
                    outline.fill(controller.playbackTheme.panelFill)
                        .opacity(controller.isExpanded && controller.selectedTab == .music ? 1 : 0)
                        .animation(tabMotion, value: controller.selectedTab)
                }
                .contentShape(outline)
        }
        .buttonStyle(NotchButtonStyle())
        .accessibilityLabel(controller.isExpanded ? "收合 Boughmate" : "展開 Boughmate")
        .overlay(alignment: .bottom) {
            if !controller.isExpanded && !controller.isResizingForToggle && controller.showsCompactText {
                compactContent.transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if controller.isExpanded && !controller.isResizingForToggle {
                ZStack(alignment: .top) {
                    expandedPage
                        .id(controller.selectedTab)
                        .transition(.opacity)
                }
                .animation(tabMotion, value: controller.selectedTab)
                .padding(.top, controller.cameraInset + Self.headerHeight)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if controller.isExpanded && !controller.isResizingForToggle {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    tabSelector
                    Spacer(minLength: 6)
                    HStack(spacing: 6) {
                        if controller.selectedTab != .appManager {
                            let showsEdit = controller.selectedTab == .home
                            HomeEditToggle(controller: controller)
                                .opacity(showsEdit ? 1 : 0)
                                .allowsHitTesting(showsEdit)
                                .accessibilityHidden(!showsEdit)
                                .animation(tabMotion, value: showsEdit)
                        }
                        Button(action: controller.showSettings) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.82))
                                .frame(width: 28, height: 28)
                                .background(.white.opacity(0.07), in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("設定")
                        .accessibilityLabel("設定")
                    }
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
                .accessibilityLabel(controller.lyrics.track?.playing == true ? "播放中，展開 Boughmate" : "已暫停，展開 Boughmate")
            }
        }
        .onHover(perform: controller.hoverChanged)
        .contextMenu {
            Button("設定⋯", action: controller.showSettings)
            Button("結束 Boughmate") { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var expandedPage: some View {
        switch controller.selectedTab {
        case .home:
            NotchHomeView(controller: controller, status: controller.systemStatus)
        case .appManager:
            appManager
        case .status:
            NotchStatusView(status: controller.systemStatus)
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
                        Text(tab == .appManager ? "總管" : tab.rawValue)
                            .lineLimit(1)
                    }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? .white : .white.opacity(0.68))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(.white.opacity(0.15))
                                    .matchedGeometryEffect(id: "selectedTab", in: tabSelection)
                                    .transition(.identity)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tab.rawValue)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .transition(.opacity)
            }
        }
        .padding(3)
        .background(.white.opacity(0.07), in: Capsule())
        .animation(tabMotion, value: controller.selectedTab)
        .animation(tabMotion, value: controller.pinnedApps)
    }

    private var appManager: some View {
        HStack(spacing: 12) {
            ForEach(NotchTab.apps, id: \.self) { app in
                let pinned = controller.pinnedApps.contains(app)
                let pinLabel = pinned ? "取消釘選\(app.rawValue)" : "釘選\(app.rawValue)"
                let tint = app == .music ? accent : Color(red: 0.51, green: 0.79, blue: 1)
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
                            Text(app.rawValue)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                        }
                        .frame(width: 104, height: 84)
                        .background(tint.opacity(0.09), in: tile)
                        .overlay { tile.strokeBorder(tint.opacity(0.18)).allowsHitTesting(false) }
                        .contentShape(tile)
                    }
                    .help(app.rawValue)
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
        .foregroundStyle(.white)
        .frame(height: Self.appManagerHeight, alignment: .top)
    }

    private var idleMusicView: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform").foregroundStyle(accent)
            Text(controller.lyrics.connection.title)
                .font(.system(size: 14, weight: .medium))
            Spacer()
            if controller.lyrics.connection.canReconnect {
                Button("重新偵測", action: controller.reconnectPlayback)
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
            }
            Button(action: controller.showMusicSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("設定")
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
                            line: playback.status == .ready ? line : playback.lyricsMessage,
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
                    PlaybackProgress(playback: playback, accent: accent, position: position, duration: duration)
                }
                if playback.track?.title?.isEmpty == false {
                    PlaybackControls(playback: playback, accent: accent, isPlaying: playback.track?.playing == true)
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
                                 supplementalAnimation: tabMotion == nil ? nil : .easeOut(duration: 0.12))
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
        .accessibilityLabel(label)
        .help(label)
    }
}

struct PlaybackProgress: View {
    let playback: LyricsPlayback
    let accent: Color
    let position: Double
    let duration: Double
    var showsTimes = true
    var trackHeight: CGFloat = 22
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
                .accessibilityLabel("播放進度")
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
