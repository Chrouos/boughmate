import SwiftUI

struct NotchHomeView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var status: SystemStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CardDrag?
    private let rowHeight: CGFloat = 49
    private let gap: CGFloat = 7

    private struct CardDrag {
        let target: HomeLayout.Card
        let frame: CGRect
    }

    private var isEditing: Bool { controller.isEditingHome }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                if isEditing {
                    Menu {
                        ForEach(availableCards) { kind in
                            Button(kind.title, systemImage: kind.icon) { controller.homeLayout.add(kind) }
                        }
                    } label: {
                        Label("新增", systemImage: "plus")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(availableCards.isEmpty || !controller.homeLayout.hasRoom)
                }
                Spacer()
                Button(isEditing ? "完成" : "編輯", systemImage: isEditing ? "checkmark" : "slider.horizontal.3") {
                    controller.isEditingHome.toggle()
                }
                .buttonStyle(.plain)
                .foregroundStyle(controller.playbackTheme.accent)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))

            if controller.homeLayout.cards.isEmpty {
                Spacer()
                if isEditing {
                    Text("從「新增」選擇卡片").font(.callout).foregroundStyle(.secondary)
                } else {
                    Button("新增首頁卡片", systemImage: "plus.square") { controller.isEditingHome = true }
                        .buttonStyle(.plain)
                }
                Spacer()
            } else {
                ScrollView {
                    GeometryReader { geometry in
                        grid(width: geometry.size.width)
                            .coordinateSpace(name: "homeGrid")
                    }
                    .frame(height: gridHeight)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .frame(height: 190)
        .foregroundStyle(.white)
    }

    private var availableCards: [HomeLayout.Kind] {
        HomeLayout.Kind.allCases.filter { kind in
            !controller.homeLayout.cards.contains(where: { $0.kind == kind })
        }
    }

    private var gridHeight: CGFloat {
        let rows = isEditing ? HomeLayout.rows : controller.homeLayout.occupiedRows
        return max(0, CGFloat(rows) * (rowHeight + gap) - gap)
    }

    private func grid(width: CGFloat) -> some View {
        let pitch = (width + gap) / CGFloat(HomeLayout.columns)
        return ZStack(alignment: .topLeading) {
            if isEditing {
                Canvas { context, size in
                    for row in 0..<HomeLayout.rows {
                        for column in 0..<HomeLayout.columns {
                            let rect = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * (rowHeight + gap),
                                              width: max(0, pitch - gap), height: rowHeight)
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
        let rowPitch = rowHeight + gap
        return CGRect(x: CGFloat(card.column) * pitch, y: CGFloat(card.row) * rowPitch,
                      width: max(0, CGFloat(card.width) * pitch - gap), height: CGFloat(card.height) * rowPitch - gap)
    }

    private func editableCard(_ card: HomeLayout.Card, pitch: CGFloat) -> some View {
        cardContent(card)
            .gesture(cardGesture(card, pitch: pitch, resizes: false))
            .overlay(alignment: .topTrailing) {
                editButton("minus.circle.fill", label: "移除\(card.kind.title)") {
                    controller.homeLayout.remove(card.kind)
                }
                .padding(3)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .gesture(cardGesture(card, pitch: pitch, resizes: true))
                    .help("拖曳調整大小")
                    .accessibilityHidden(true)
            }
            .contextMenu {
                Button("往左移") { shift(card, columns: -1) }.disabled(card.column == 0)
                Button("往右移") { shift(card, columns: 1) }.disabled(card.column + card.width == HomeLayout.columns)
                Button("往上移") { shift(card, rows: -1) }.disabled(card.row == 0)
                Button("往下移") { shift(card, rows: 1) }.disabled(card.row + card.height == HomeLayout.rows)
                Button("加寬") { resize(card, columns: 1) }.disabled(card.column + card.width == HomeLayout.columns)
                Button("縮窄") { resize(card, columns: -1) }.disabled(card.width == HomeLayout.minimumWidth)
                Button("加高") { resize(card, rows: 1) }
                    .disabled(card.height == HomeLayout.maximumHeight || card.row + card.height == HomeLayout.rows)
                Button("縮短") { resize(card, rows: -1) }.disabled(card.height == 1)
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
        let rowPitch = rowHeight + gap
        var rect = frame(for: card, pitch: pitch)
        var target = card
        if resizes {
            let maximumWidth = HomeLayout.columns - card.column
            let maximumHeight = min(HomeLayout.maximumHeight, HomeLayout.rows - card.row)
            rect.size.width = min(max(rect.width + translation.width, CGFloat(HomeLayout.minimumWidth) * pitch - gap),
                                  CGFloat(maximumWidth) * pitch - gap)
            rect.size.height = min(max(rect.height + translation.height, rowHeight), CGFloat(maximumHeight) * rowPitch - gap)
            target.width = Int(((rect.width + gap) / pitch).rounded())
            target.height = Int(((rect.height + gap) / rowPitch).rounded())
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
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
            _ = controller.homeLayout.place(target)
        }
    }

    private func editButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func cardContent(_ card: HomeLayout.Card) -> some View {
        let tint = card.kind == .music ? controller.playbackTheme.accent : card.kind.statusTint
        let artwork = card.kind == .music ? controller.lyrics.artwork : nil
        let track = card.kind == .music ? controller.lyrics.track : nil
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Group {
                    if let artwork {
                        Image(nsImage: artwork).resizable().scaledToFill()
                    } else {
                        Image(systemName: card.kind.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                }
                .frame(width: 27, height: 27)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track?.artist.flatMap { $0.isEmpty ? nil : $0 } ?? card.kind.title)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(tint)
                    Text(value(for: card.kind))
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.72)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if !isEditing, card.width >= 4, let track {
                    let playing = track.playing == true
                    Button {
                        controller.lyrics.send(.toggle)
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .frame(width: 26, height: 26)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(playing ? "暫停" : "播放")
                    .foregroundStyle(tint)
                }
            }
            if card.height > 1, let fraction = fraction(for: card.kind) {
                ProgressView(value: fraction)
                    .tint(tint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.trailing, isEditing ? 14 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
        .contentShape(RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
    }

    private func fraction(for kind: HomeLayout.Kind) -> Double? {
        let snapshot = status.snapshot
        switch kind {
        case .cpu: return snapshot?.cpu
        case .memory: return snapshot?.memory.map { Double($0.used) / Double($0.total) }
        case .battery: return snapshot?.battery?.fraction
        case .music, .thermal: return nil
        }
    }

    private func value(for kind: HomeLayout.Kind) -> String {
        let snapshot = status.snapshot
        switch kind {
        case .music: return controller.lyrics.track?.title ?? "未播放"
        case .cpu: return NotchStatusView.percent(snapshot?.cpu)
        case .memory: return snapshot?.memory.map(NotchStatusView.memoryValue) ?? "—"
        case .battery: return NotchStatusView.percent(snapshot?.battery?.fraction)
        case .thermal: return snapshot.map { NotchStatusView.thermalLabel($0.thermal) } ?? "—"
        }
    }
}

private extension HomeLayout.Kind {
    var statusTint: Color {
        switch self {
        case .cpu: Color(red: 0.51, green: 0.79, blue: 1)
        case .memory: Color(red: 0.80, green: 0.68, blue: 1)
        case .battery: Color(red: 0.53, green: 0.94, blue: 0.76)
        case .thermal: Color(red: 1, green: 0.71, blue: 0.56)
        case .music: .white
        }
    }
}
