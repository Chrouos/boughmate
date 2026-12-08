import SwiftUI

struct NotchHomeView: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }
    @ObservedObject var status: SystemStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CardDrag?
    private static let rowHeight: CGFloat = 54
    private static let gap: CGFloat = 10
    private static let headerHeight: CGFloat = 28
    private static let bottomInset: CGFloat = 16

    private struct CardDrag {
        let target: HomeLayout.Card
        let frame: CGRect
    }

    private var isEditing: Bool { controller.isEditingHome }
    private var animatesHover: Bool { !reduceMotion && controller.motion != .off }

    var body: some View {
        VStack(spacing: Self.gap) {
            if isEditing && !availableCards.isEmpty {
                addCardChoices
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .frame(height: Self.headerHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Group {
                if controller.homeLayout.cards.isEmpty {
                    if isEditing {
                        Text(language.text("選擇上方的卡片來新增")).font(.callout).foregroundStyle(.secondary)
                    } else {
                        Button {
                            controller.isEditingHome = true
                        } label: {
                            Label(language.text("新增首頁卡片"), systemImage: "plus.square")
                                .padding(.horizontal, 10)
                                .frame(height: Self.headerHeight)
                                .modifier(HomeEditHover(animates: animatesHover))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    GeometryReader { geometry in
                        grid(width: geometry.size.width)
                            .coordinateSpace(name: "homeGrid")
                    }
                }
            }
            .frame(height: Self.gridHeight(controller.homeLayout, editing: isEditing))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Self.bottomInset)
        .foregroundStyle(.white)
    }

    private var addCardChoices: some View {
        let hasRoom = controller.homeLayout.hasRoom
        return HStack(spacing: 5) {
            Text(language.text("新增"))
                .foregroundStyle(.white.opacity(0.62))
                .accessibilityHidden(true)
            ForEach(availableCards) { kind in
                let addLabel = language.text("新增") + (language == .english ? " " : "") + language.text(kind.title)
                Button {
                    controller.homeLayout.add(kind)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: kind.icon)
                            .accessibilityHidden(true)
                        Text(language.text(kind.title))
                    }
                    .padding(.horizontal, 7)
                    .frame(height: Self.headerHeight)
                    .modifier(HomeEditHover(animates: animatesHover))
                }
                .buttonStyle(.plain)
                .disabled(!hasRoom)
                .opacity(hasRoom ? 1 : 0.45)
                .accessibilityLabel(addLabel)
                .help(hasRoom ? addLabel : language.text("首頁沒有足夠空間"))
            }
        }
        .lineLimit(1)
    }

    private var availableCards: [HomeLayout.Kind] {
        HomeLayout.Kind.allCases.filter { kind in
            !controller.homeLayout.cards.contains(where: { $0.kind == kind })
        }
    }

    static func contentHeight(_ layout: HomeLayout, editing: Bool) -> CGFloat {
        let addControlsHeight = editing && layout.cards.count < HomeLayout.Kind.allCases.count ? headerHeight + gap : 0
        return addControlsHeight + gridHeight(layout, editing: editing) + bottomInset
    }

    private static func gridHeight(_ layout: HomeLayout, editing: Bool) -> CGFloat {
        guard !layout.cards.isEmpty else { return rowHeight }
        let rows = editing ? HomeLayout.rows : layout.occupiedRows
        return CGFloat(rows) * (rowHeight + gap) - gap
    }

    private func grid(width: CGFloat) -> some View {
        let pitch = (width + Self.gap) / CGFloat(HomeLayout.columns)
        return ZStack(alignment: .topLeading) {
            if isEditing {
                Canvas { context, size in
                    for row in 0..<HomeLayout.rows {
                        for column in 0..<HomeLayout.columns {
                            let rect = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * (Self.rowHeight + Self.gap),
                                              width: max(0, pitch - Self.gap), height: Self.rowHeight)
                            context.stroke(Path(roundedRect: rect, cornerRadius: 8),
                                           with: .color(.white.opacity(0.13)), lineWidth: 1)
                        }
                    }
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                if let drag {
                    let target = frame(for: drag.target, pitch: pitch)
                    RoundedRectangle(cornerRadius: 13)
                        .strokeBorder(controller.playbackTheme.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: target.width, height: target.height)
                        .offset(x: target.minX, y: target.minY)
                        .allowsHitTesting(false)
                }
            }
            ForEach(controller.homeLayout.cards) { card in
                let activeDrag = drag.flatMap { $0.target.kind == card.kind ? $0 : nil }
                let rect = activeDrag?.frame ?? frame(for: card, pitch: pitch)
                Group {
                    if isEditing {
                        editableCard(card, pitch: pitch)
                    } else {
                        cardContent(card)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .zIndex(activeDrag == nil ? 0 : 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func frame(for card: HomeLayout.Card, pitch: CGFloat) -> CGRect {
        let rowPitch = Self.rowHeight + Self.gap
        return CGRect(x: CGFloat(card.column) * pitch, y: CGFloat(card.row) * rowPitch,
                      width: max(0, CGFloat(card.width) * pitch - Self.gap), height: CGFloat(card.height) * rowPitch - Self.gap)
    }

    private func editableCard(_ card: HomeLayout.Card, pitch: CGFloat) -> some View {
        cardContent(card)
            .gesture(cardGesture(card, pitch: pitch, resizes: false))
            .overlay(alignment: .topTrailing) {
                editButton("minus.circle.fill", label: language.text("移除") + language.text(card.kind.title)) {
                    controller.homeLayout.remove(card.kind)
                }
                .padding(2)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 25, height: 25)
                    .modifier(HomeEditHover(animates: animatesHover, restingOpacity: 0.06))
                    .gesture(cardGesture(card, pitch: pitch, resizes: true))
                    .padding(2)
                    .help(language.text("拖曳調整大小"))
                    .accessibilityHidden(true)
            }
            .contextMenu {
                Button(language.text("往左移")) { shift(card, columns: -1) }.disabled(card.column == 0)
                Button(language.text("往右移")) { shift(card, columns: 1) }.disabled(card.column + card.width == HomeLayout.columns)
                Button(language.text("往上移")) { shift(card, rows: -1) }.disabled(card.row == 0)
                Button(language.text("往下移")) { shift(card, rows: 1) }.disabled(card.row + card.height == HomeLayout.rows)
                Button(language.text("加寬")) { resize(card, columns: 1) }.disabled(card.column + card.width == HomeLayout.columns)
                Button(language.text("縮窄")) { resize(card, columns: -1) }.disabled(card.width == HomeLayout.minimumWidth)
                Button(language.text("加高")) { resize(card, rows: 1) }
                    .disabled(card.height == HomeLayout.maximumHeight || card.row + card.height == HomeLayout.rows)
                Button(language.text("縮短")) { resize(card, rows: -1) }.disabled(card.height == 1)
            }
    }

    private func cardGesture(_ card: HomeLayout.Card, pitch: CGFloat, resizes: Bool) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("homeGrid"))
            .updating($drag) { value, state, _ in
                state = dragPreview(card, pitch: pitch, translation: value.translation, resizes: resizes)
            }
            .onEnded { value in
                let target = dragPreview(card, pitch: pitch, translation: value.translation, resizes: resizes).target
                commit(target)
            }
    }

    private func dragPreview(_ card: HomeLayout.Card, pitch: CGFloat,
                             translation: CGSize, resizes: Bool) -> CardDrag {
        let rowPitch = Self.rowHeight + Self.gap
        var rect = frame(for: card, pitch: pitch)
        var target = card
        if resizes {
            let maximumWidth = HomeLayout.columns - card.column
            let maximumHeight = min(HomeLayout.maximumHeight, HomeLayout.rows - card.row)
            rect.size.width = min(max(rect.width + translation.width, CGFloat(HomeLayout.minimumWidth) * pitch - Self.gap),
                                  CGFloat(maximumWidth) * pitch - Self.gap)
            rect.size.height = min(max(rect.height + translation.height, Self.rowHeight), CGFloat(maximumHeight) * rowPitch - Self.gap)
            target.width = Int(((rect.width + Self.gap) / pitch).rounded())
            target.height = Int(((rect.height + Self.gap) / rowPitch).rounded())
        } else {
            rect.origin.x = min(max(0, rect.minX + translation.width), CGFloat(HomeLayout.columns - card.width) * pitch)
            rect.origin.y = min(max(0, rect.minY + translation.height), CGFloat(HomeLayout.rows - card.height) * rowPitch)
            target.column = Int((rect.minX / pitch).rounded())
            target.row = Int((rect.minY / rowPitch).rounded())
        }
        return CardDrag(target: target, frame: rect)
    }

    private func shift(_ card: HomeLayout.Card, columns: Int = 0, rows: Int = 0) {
        var target = card
        target.column += columns
        target.row += rows
        commit(target)
    }

    private func resize(_ card: HomeLayout.Card, columns: Int = 0, rows: Int = 0) {
        var target = card
        target.width += columns
        target.height += rows
        commit(target)
    }

    private func commit(_ target: HomeLayout.Card) {
        withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) {
            _ = controller.homeLayout.place(target)
        }
    }

    private func editButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 25, height: 25)
                .modifier(HomeEditHover(animates: animatesHover, restingOpacity: 0.06))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func cardContent(_ card: HomeLayout.Card) -> some View {
        let tone = tone(for: card.kind)
        let shape = RoundedRectangle(cornerRadius: 13)
        return Group {
            if card.kind == .music {
                musicCard
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Image(systemName: card.kind.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tone.tint)
                            .frame(width: 27, height: 27)
                            .background(tone.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                            .accessibilityHidden(true)
                        if card.kind == .network {
                            let rate = status.snapshot?.network
                            VStack(alignment: .leading, spacing: 3) {
                                NetworkRateLabel(bytesPerSecond: rate?.download, direction: .download, fontSize: 11, language: language)
                                NetworkRateLabel(bytesPerSecond: rate?.upload, direction: .upload, fontSize: 11, language: language)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        } else {
                            cardLabels(title: card.kind == .disk ? language.text("磁碟可用空間") : language.text(card.kind.title),
                                       value: value(for: card.kind), tone: tone)
                        }
                    }
                    if card.height > 1, let fraction = fraction(for: card.kind) {
                        ProgressView(value: fraction)
                            .tint(tone.tint)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 8)
        .padding(.trailing, isEditing ? 14 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            shape.fill(tone.cardFill)
                .overlay { shape.strokeBorder(tone.cardBorder) }
        }
        .contentShape(shape)
    }

    private var musicCard: some View {
        GeometryReader { geometry in
            let playback = controller.lyrics
            let track = playback.track
            let showsTransport = !isEditing && track != nil && geometry.size.height >= 106
            let showsInlineTransport = !isEditing && track != nil && !showsTransport && geometry.size.width >= 280
            let showsPlayButton = !isEditing && track != nil && geometry.size.width >= 115
            let isPlaying = track?.playing == true
            let accent = track == nil ? StatusTone.unavailable.tint : controller.playbackTheme.accent
            let artworkSize: CGFloat = showsTransport && geometry.size.height >= 150 ? 44 : 27

            VStack(spacing: 6) {
                HStack(spacing: 7) {
                    Group {
                        if let artwork = playback.artwork {
                            Image(nsImage: artwork).resizable().scaledToFill()
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(accent)
                        }
                    }
                    .frame(width: artworkSize, height: artworkSize)
                    .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                    cardLabels(title: track?.artist.flatMap { $0.isEmpty ? nil : $0 } ?? language.text("音樂"),
                               value: track?.title ?? language.text("未播放"), tone: .unavailable)
                    Spacer(minLength: 0)
                    if showsInlineTransport {
                        PlaybackControls(playback: playback, accent: accent, isPlaying: isPlaying, buttonHeight: 22, language: language)
                            .frame(width: 104)
                    } else if showsPlayButton && !showsTransport {
                        Button {
                            playback.send(.toggle)
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .frame(width: 26, height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isPlaying ? language.text("暫停") : language.text("播放"))
                        .foregroundStyle(accent)
                    }
                }
                if (showsTransport || showsInlineTransport), let duration = track?.duration, duration > 0 {
                    TimelineView(.animation(minimumInterval: 0.25, paused: !isPlaying)) { context in
                        PlaybackProgress(playback: playback, accent: accent,
                                         position: playback.position(at: context.date), duration: duration,
                                         showsTimes: geometry.size.width >= 170,
                                         trackHeight: showsInlineTransport ? 14 : 22, language: language)
                    }
                }
                if showsTransport {
                    PlaybackControls(playback: playback, accent: accent, isPlaying: isPlaying, buttonHeight: 26, language: language)
                }
            }
            .padding(.horizontal, showsTransport && geometry.size.width >= 170 ? 8 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }

    private func cardLabels(title: String, value: String, tone: StatusTone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tone.valueColor)
                .minimumScaleFactor(0.72)
        }
        .lineLimit(1)
    }

    private func tone(for kind: HomeLayout.Kind) -> StatusTone {
        let snapshot = status.snapshot
        switch kind {
        case .cpu: return snapshot?.cpu == nil ? .unavailable : .normal
        case .memory: return snapshot?.memory == nil ? .unavailable : .normal
        case .battery: return .battery(snapshot?.battery)
        case .thermal: return .thermal(snapshot?.thermal)
        case .disk: return .disk(snapshot?.disk)
        case .network: return snapshot?.network == nil ? .unavailable : .normal
        case .music: return .unavailable
        }
    }

    private func fraction(for kind: HomeLayout.Kind) -> Double? {
        let snapshot = status.snapshot
        switch kind {
        case .cpu: return snapshot?.cpu
        case .memory: return snapshot?.memory.map { Double($0.used) / Double($0.total) }
        case .battery: return snapshot?.battery?.fraction
        case .disk: return snapshot?.disk?.usedFraction
        case .music, .thermal, .network: return nil
        }
    }

    private func value(for kind: HomeLayout.Kind) -> String {
        let snapshot = status.snapshot
        switch kind {
        case .music: return controller.lyrics.track?.title ?? language.text("未播放")
        case .cpu: return NotchStatusView.percent(snapshot?.cpu)
        case .memory: return snapshot?.memory.map(NotchStatusView.memoryValue) ?? "—"
        case .battery: return NotchStatusView.percent(snapshot?.battery?.fraction)
        case .thermal:
            return snapshot.map { language.text(NotchStatusView.thermalLabel($0.thermal)) } ?? "—"
        case .disk: return snapshot?.disk.map { NotchStatusView.bytes($0.free) } ?? "—"
        case .network: return "—"
        }
    }
}

struct HomeEditToggle: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let editing = controller.isEditingHome
        let accent = controller.playbackTheme.accent
        Button {
            controller.isEditingHome.toggle()
        } label: {
            Label(editing ? language.text("完成") : language.text("編輯"), systemImage: editing ? "checkmark" : "slider.horizontal.3")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .foregroundStyle(accent)
                .modifier(HomeEditHover(animates: !reduceMotion && controller.motion != .off, tint: accent))
        }
        .buttonStyle(.plain)
    }
}

private struct HomeEditHover: ViewModifier {
    let animates: Bool
    var tint: Color = .white
    var restingOpacity = 0.09

    @Environment(\.isEnabled) private var isEnabled
    private var hover = State(wrappedValue: false)

    func body(content: Content) -> some View {
        let highlighted = isEnabled && hover.wrappedValue
        content
            .background {
                Capsule().fill(tint.opacity(restingOpacity))
                    .overlay {
                        Capsule().fill(tint.opacity(0.14))
                            .opacity(highlighted ? 1 : 0)
                            .animation(animates ? .easeOut(duration: 0.12) : nil, value: highlighted)
                    }
            }
            .contentShape(Rectangle())
            .onHover { hover.wrappedValue = $0 }
    }
}
