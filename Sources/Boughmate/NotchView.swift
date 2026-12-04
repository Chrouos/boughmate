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

struct NotchView: View {
    @ObservedObject var controller: NotchController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var scrubPosition: Double?

    private var accent: Color { controller.playbackTheme.accent }
    private let artworkWidth: CGFloat = 44
    private let artworkSpacing: CGFloat = 11

    var body: some View {
        let radius: CGFloat = 18
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
        Button(action: controller.toggle) {
            outline.fill(.black)
                .overlay {
                    if controller.isExpanded {
                        outline.fill(controller.playbackTheme.panelFill)
                    }
                }
                .contentShape(outline)
        }
        .buttonStyle(NotchButtonStyle())
        .accessibilityLabel(controller.isExpanded ? "收合 Boughmate" : "展開 Boughmate")
        .overlay(alignment: .bottom) {
            if !controller.isResizingForToggle {
                if controller.isExpanded && controller.selectedTab == .home {
                    NotchHomeView(controller: controller, status: controller.systemStatus)
                        .transition(.opacity)
                } else if controller.isExpanded && controller.selectedTab == .appManager {
                    appManager.transition(.opacity)
                } else if controller.isExpanded && controller.selectedTab == .status {
                    NotchStatusView(status: controller.systemStatus)
                        .transition(.opacity)
                } else if controller.isExpanded && controller.lyrics.track == nil {
                    idleMusicView.transition(.opacity)
                } else if controller.isExpanded {
                    lyricsContent.transition(.opacity)
                } else if controller.showsCompactDisc || controller.showsCompactText {
                    compactContent.transition(.opacity)
                }
            }
        }
        .overlay(alignment: .top) {
            if controller.isExpanded && !controller.isResizingForToggle {
                tabSelector.padding(.top, controller.cameraInset + 8)
            }
        }
        .clipShape(outline)
        .onHover(perform: controller.hoverChanged)
        .contextMenu {
            Button("設定⋯", action: controller.showSettings)
            Button("結束 Boughmate") { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                        .foregroundStyle(selected ? accent : .white.opacity(0.72))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(selected ? accent.opacity(0.15) : .clear, in: Capsule())
                        .contentShape(Capsule())
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selected)
                }
                .buttonStyle(.plain)
                .help(tab.rawValue)
                .accessibilityLabel(tab.rawValue)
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
                        .frame(width: 80, height: 80)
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
        .padding(.top, 24)
        .frame(height: 190, alignment: .top)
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
        .padding(.bottom, 17)
        .foregroundStyle(.white)
    }

    private var lyricsContent: some View {
        let playback = controller.lyrics
        return TimelineView(.animation(minimumInterval: 0.25, paused: playback.track?.playing != true)) { context in
            let position = playback.position(at: context.date)
            let line = playback.lyrics?.line(at: position)
            VStack(alignment: .leading, spacing: 10) {
                trackHeader(title: playback.track?.title ?? "",
                            subtitle: playback.track?.artist ?? "",
                            artwork: playback.artwork)
                    .allowsHitTesting(false)
                if let duration = playback.track?.duration, duration > 0 {
                    AnimatedLyricLine(
                        line: playback.status == .ready ? line : playback.lyricsMessage,
                        style: playback.status == .ready ? controller.lyricTransition : .off,
                        height: 41,
                        alignment: .leading
                    )
                        .foregroundStyle(playback.status == .ready ? .white : .secondary)
                        .font(.system(size: 16, weight: .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.leading, artworkWidth + artworkSpacing)
                        .allowsHitTesting(false)
                    playbackProgress(position: position, duration: duration)
                }
                if playback.track?.title?.isEmpty == false {
                    playbackControls(isPlaying: playback.track?.playing == true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
            .frame(height: 192)
        }
        .foregroundStyle(.white)
    }

    private var compactContent: some View {
        let hasCamera = controller.cameraWidth > 0
        let discBesideCamera = hasCamera && controller.showsCompactDisc
        return HStack(spacing: 6) {
            if controller.showsCompactDisc && !discBesideCamera {
                compactDisc(controller.lyrics)
            }
            if controller.showsCompactText {
                compactText.frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, controller.cameraInset)
        .overlay(alignment: .topLeading) {
            if discBesideCamera {
                let sideWidth = max(0, (controller.shapeSize.width - controller.cameraWidth) / 2)
                compactDisc(controller.lyrics)
                    .frame(width: sideWidth, height: controller.cameraInset)
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var compactText: some View {
        let playback = controller.lyrics
        if controller.compactContent == .lyrics, let lyrics = playback.lyrics {
            TimelineView(.animation(minimumInterval: 0.25, paused: playback.track?.playing != true)) { context in
                AnimatedLyricLine(line: lyrics.line(at: playback.position(at: context.date)) ?? playback.track?.title,
                                  style: controller.lyricTransition, height: 26)
                    .lineLimit(1)
            }
        } else if controller.compactContent.isSystemStatus {
            CompactStatusLabel(status: controller.systemStatus, content: controller.compactContent)
        } else if let title = playback.track?.title {
            Text(verbatim: title).lineLimit(1)
        }
    }

    private func compactDisc(_ playback: LyricsPlayback) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || playback.track?.playing != true)) { context in
            let position = playback.position(at: context.date)
            discArtwork(playback.artwork)
                .rotationEffect(.degrees(reduceMotion ? 0 : position.truncatingRemainder(dividingBy: 9) * 40))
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

    private func playbackControls(isPlaying: Bool) -> some View {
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
            controller.lyrics.send(command)
        } label: {
            Image(systemName: icon)
                .font(.system(size: isPrimary ? 15 : 13, weight: .semibold))
                .foregroundStyle(isPrimary ? accent : .white.opacity(0.8))
                .frame(width: isPrimary ? 44 : 38, height: 32)
                .background(isPrimary ? accent.opacity(0.16) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private func playbackProgress(position: Double, duration: Double) -> some View {
        let shownPosition = scrubPosition ?? position
        let elapsed = Duration.seconds(shownPosition.rounded(.down)).formatted(.time(pattern: .minuteSecond))
        let remaining = Duration.seconds(max(0, duration - shownPosition).rounded(.up))
            .formatted(.time(pattern: .minuteSecond))
        return HStack(spacing: 9) {
            Text(elapsed).frame(width: 34, alignment: .leading)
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
                            controller.lyrics.seek(to: scrubTime(at: event.location.x, width: width, duration: duration))
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放進度")
                .accessibilityValue(elapsed)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: controller.lyrics.seek(to: position + 5)
                    case .decrement: controller.lyrics.seek(to: position - 5)
                    @unknown default: break
                    }
                }
            }
            .frame(height: 22)
            Text("−" + remaining).frame(width: 36, alignment: .trailing)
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
