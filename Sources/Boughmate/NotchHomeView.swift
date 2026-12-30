import AppKit
import SwiftUI

/// The Home page: the cards on their grid, and moving, resizing, adding and removing them.
struct NotchHomeView: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }
    @ObservedObject var status: SystemStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Cleared together with the layout change on a drop, so the card moves straight to its new cell.
    /// A gesture state clears by itself first, which sends the card back toward its old one.
    private var cardDrag = State<CardDrag?>(initialValue: nil)
    private var drag: CardDrag? { cardDrag.wrappedValue }
    @GestureState private var isDraggingCard = false
    @GestureState private var galleryDrag: GalleryDrag?
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias WidthState = State<CGFloat>
    private typealias GalleryNavigationState = State<GalleryNavigation>
    @WidthState private var contentWidth: CGFloat = 0
    @GalleryNavigationState private var galleryNavigation = GalleryNavigation()
    /// The card being edited is outlined: the one under the pointer, or else the one just added.
    private var hoveredCard = State<HomeLayout.Kind?>(initialValue: nil)
    private var addedCard = State<HomeLayout.Kind?>(initialValue: nil)
    /// The card last dropped from the gallery. It is already under the pointer, so it does not fade in.
    private var droppedCard = State<HomeLayout.Kind?>(initialValue: nil)

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(controller: NotchController, status: SystemStatus) {
        _controller = ObservedObject(wrappedValue: controller)
        _status = ObservedObject(wrappedValue: status)
    }
    private static let rowHeight: CGFloat = 54
    /// Narrower than this, a card is one column wide and shows its glyph over a short reading.
    static let narrowCardWidth: CGFloat = 70
    private static let gap: CGFloat = 10
    private static let headerHeight: CGFloat = 28
    private static let bottomInset: CGFloat = 16
    private static let galleryHeaderHeight: CGFloat = 22
    private static let galleryItemWidth: CGFloat = 132
    private static let galleryItemSpacing: CGFloat = 8
    private static let galleryDividerWidth: CGFloat = 1
    private static let galleryStripHeight: CGFloat = rowHeight + 18

    private struct CardDrag {
        let target: HomeLayout.Card
        let frame: CGRect
        /// Whether the other cards can make room; a target that cannot is outlined in red.
        let fits: Bool
    }

    private struct GalleryDrag {
        let kind: HomeLayout.Kind
        let location: CGPoint
        let target: HomeLayout.Card?
    }

    private struct GalleryNavigation: Equatable {
        var previous: HomeLayout.Kind?
        var next: HomeLayout.Kind?
    }

    private var isEditing: Bool { controller.isEditingHome }
    private var showsGallery: Bool { controller.isShowingCardGallery && !availableCards.isEmpty }
    private var codexRefreshInterval: Int? {
        showsGallery || (controller.homeShowsCodex && controller.homeLayout.cards.contains { $0.kind == .codex })
            ? controller.visibleCodexRefreshInterval : nil
    }
    private var animatesHover: Bool { !reduceMotion && controller.motion != .off }
    private var pitch: CGFloat { (contentWidth + Self.gap) / CGFloat(HomeLayout.columns) }
    private var gridTop: CGFloat {
        isEditing ? Self.addAreaHeight(gallery: showsGallery) + Self.gap : 0
    }

    var body: some View {
        VStack(spacing: Self.gap) {
            // The editing row stays while editing, even with every widget placed, so Undo is always there.
            if isEditing {
                Group {
                    if showsGallery {
                        cardGallery
                    } else {
                        HStack(spacing: 6) {
                            if !availableCards.isEmpty { openGalleryButton }
                            Spacer(minLength: 0)
                            if !controller.homeLayout.cards.isEmpty {
                                Text(language.text("拖曳卡片移動，拉右下角縮放"))
                                    .font(.system(size: 10, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.5))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            undoButton
                        }
                    }
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .frame(height: Self.addAreaHeight(gallery: showsGallery), alignment: .top)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Group {
                if controller.homeLayout.cards.isEmpty && !isEditing {
                    Button {
                        controller.isEditingHome = true
                        controller.isShowingCardGallery = true
                    } label: {
                        Label(language.text("新增首頁卡片"), systemImage: "plus.square")
                            .padding(.horizontal, 10)
                            .frame(height: Self.headerHeight)
                            .hoverHighlight(Capsule(), resting: 0.09, hover: 0.14)
                    }
                    .buttonStyle(.plain)
                } else {
                    GeometryReader { geometry in
                        grid(width: geometry.size.width)
                            .coordinateSpace(name: "homeGrid")
                    }
                }
            }
            .frame(height: Self.gridHeight(controller.homeLayout, editing: isEditing))
        }
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { contentWidth = geometry.size.width }
                    .onChange(of: geometry.size.width) { _, width in contentWidth = width }
            }
        }
        .overlay(alignment: .topLeading) {
            if let galleryDrag {
                let size = CGSize(width: Self.galleryItemWidth, height: Self.rowHeight)
                cardContent(HomeLayout.Card(kind: galleryDrag.kind), preview: true)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(1.04)
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                    .opacity(0.92)
                    .offset(x: galleryDrag.location.x - size.width / 2, y: galleryDrag.location.y - size.height / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .coordinateSpace(name: "homeRoot")
        .padding(.horizontal, 16)
        .padding(.bottom, Self.bottomInset)
        .foregroundStyle(.white)
        .onChange(of: isEditing) {
            hoveredCard.wrappedValue = nil
            addedCard.wrappedValue = nil
            cardDrag.wrappedValue = nil
        }
        // A drag that is cancelled never ends; the card goes back.
        .onChange(of: isDraggingCard) { _, dragging in
            if !dragging, drag != nil {
                withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) { cardDrag.wrappedValue = nil }
            }
        }
        .task(id: codexRefreshInterval) {
            if codexRefreshInterval != nil { await controller.monitorCodexUsage() }
        }
    }

    private var openGalleryButton: some View {
        Button {
            withAnimation(animatesHover ? .easeOut(duration: 0.18) : nil) { controller.isShowingCardGallery = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").accessibilityHidden(true)
                Text(language.text("新增小工具"))
                Text(verbatim: "\(availableCards.count)")
                    .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                    .padding(.horizontal, 5)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(.white.opacity(0.14), in: Capsule())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: Self.headerHeight)
            .hoverHighlight(Capsule(), resting: 0.09, hover: 0.14)
        }
        .buttonStyle(.press)
        .accessibilityValue(language.format("可新增 %@", "\(availableCards.count)"))
    }

    /// Steps back through the changes made in this editing session.
    private var undoButton: some View {
        let unavailable = controller.homeLayoutUndoStack.isEmpty
        return Button {
            withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) { controller.undoHomeLayoutChange() }
        } label: {
            Label(language.text("復原"), systemImage: "arrow.uturn.backward")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .hoverHighlight(Capsule(), resting: 0.09, hover: 0.14)
        }
        .buttonStyle(.press)
        .disabled(unavailable)
        .opacity(unavailable ? 0.4 : 1)
        .help(language.text("復原上一個變更"))
        .accessibilityLabel(language.text("復原上一個變更"))
    }

    // A widget gallery: live previews that can be clicked or dragged onto a cell of the grid.
    private var cardGallery: some View {
        let cards = availableCards
        let groupStarts = Set(zip(cards, cards.dropFirst()).compactMap { previous, next in
            previous.group == next.group ? nil : next
        })
        var itemEnd: CGFloat = 0
        let items = cards.map { kind in
            let start = itemEnd + (kind == cards.first ? 0 : Self.galleryItemSpacing)
            let divider = groupStarts.contains(kind) ? Self.galleryDividerWidth + Self.galleryItemSpacing : 0
            let width = Self.galleryItemWidth + divider
            itemEnd = start + width
            return (kind: kind, start: start, end: itemEnd)
        }
        return ScrollViewReader { scroll in
            galleryContent(cards, groupStarts: groupStarts, overflows: itemEnd > contentWidth + 0.5, scroll: scroll) { offset in
                GalleryNavigation(
                    previous: items.last { $0.start < offset - 0.5 }?.kind,
                    next: items.first { $0.end > offset + contentWidth + 0.5 }?.kind
                )
            }
        }
        .onDisappear { galleryNavigation = GalleryNavigation() }
    }

    private func galleryContent(
        _ cards: [HomeLayout.Kind], groupStarts: Set<HomeLayout.Kind>, overflows: Bool,
        scroll: ScrollViewProxy, navigationAt: @escaping (CGFloat) -> GalleryNavigation
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(language.text("小工具"))
                    .fixedSize()
                Text(language.text(controller.homeLayout.hasRoom ? "點選或拖曳到下方格線" : "首頁沒有足夠空間"))
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if overflows {
                    galleryScrollButton(galleryNavigation.previous, icon: "chevron.left", title: "上一個小工具",
                                        anchor: .leading, scroll: scroll)
                    galleryScrollButton(galleryNavigation.next, icon: "chevron.right", title: "下一個小工具",
                                        anchor: .trailing, scroll: scroll)
                }
                undoButton
                Button {
                    withAnimation(animatesHover ? .easeOut(duration: 0.18) : nil) { controller.isShowingCardGallery = false }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 22, height: 22)
                        .hoverHighlight(Capsule(), resting: 0.09, hover: 0.14)
                }
                .buttonStyle(.press)
                .help(language.text("收起小工具"))
                .accessibilityLabel(language.text("收起小工具"))
            }
            .frame(height: Self.galleryHeaderHeight)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Self.galleryItemSpacing) {
                    ForEach(cards) { kind in
                        HStack(alignment: .top, spacing: Self.galleryItemSpacing) {
                            if groupStarts.contains(kind) {
                                Capsule()
                                    .fill(.white.opacity(0.14))
                                    .frame(width: Self.galleryDividerWidth, height: Self.rowHeight - 14)
                                    .padding(.top, 7)
                                    .accessibilityHidden(true)
                            }
                            galleryItem(kind)
                                .frame(width: Self.galleryItemWidth)
                        }
                        .id(kind)
                    }
                }
                .background {
                    if overflows {
                        HomeGalleryWheelScroll()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .onGeometryChange(for: GalleryNavigation.self) { geometry in
                    navigationAt(-geometry.frame(in: .named("homeGallery")).minX)
                } action: { navigation in
                    galleryNavigation = navigation
                }
            }
            .coordinateSpace(name: "homeGallery")
            .scrollIndicators(.never)
            .frame(height: Self.galleryStripHeight)
        }
    }

    private func galleryScrollButton(
        _ target: HomeLayout.Kind?, icon: String, title: String, anchor: UnitPoint, scroll: ScrollViewProxy
    ) -> some View {
        Button {
            guard let target else { return }
            withAnimation(animatesHover ? .easeOut(duration: 0.18) : nil) {
                scroll.scrollTo(target, anchor: anchor)
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 22, height: 22)
                .hoverHighlight(Capsule(), resting: 0.09, hover: 0.14)
        }
        .buttonStyle(.press)
        .disabled(target == nil)
        .opacity(target == nil ? 0.35 : 1)
        .help(language.text(title))
        .accessibilityLabel(language.text(title))
    }

    private func galleryItem(_ kind: HomeLayout.Kind) -> some View {
        let hasRoom = controller.homeLayout.hasRoom
        let addLabel = language.format("新增%@", language.text(kind.title))
        let isDragging = galleryDrag?.kind == kind
        return VStack(spacing: 4) {
            cardContent(HomeLayout.Card(kind: kind), preview: true)
                .frame(width: Self.galleryItemWidth, height: Self.rowHeight)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.white, .white.opacity(0.22))
                        .padding(4)
                        .accessibilityHidden(true)
                }
                .allowsHitTesting(false)
            Text(language.text(kind.title))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
        }
        .opacity(isDragging ? 0.35 : hasRoom ? 1 : 0.45)
        .contentShape(Rectangle())
        .onTapGesture { if hasRoom { add(kind) } }
        .gesture(galleryGesture(kind), including: hasRoom ? .all : .none)
        .help(hasRoom ? addLabel : language.text("首頁沒有足夠空間"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(addLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if hasRoom { add(kind) } }
    }

    private func galleryGesture(_ kind: HomeLayout.Kind) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("homeRoot"))
            .updating($galleryDrag) { value, state, _ in
                state = GalleryDrag(kind: kind, location: value.location, target: dropTarget(kind, at: value.location))
            }
            .onEnded { value in
                guard let target = dropTarget(kind, at: value.location) else { return }
                withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) {
                    _ = controller.homeLayout.insert(kind, column: target.column, row: target.row)
                    droppedCard.wrappedValue = kind
                    addedCard.wrappedValue = kind
                    hoveredCard.wrappedValue = nil
                }
            }
    }

    private func dropTarget(_ kind: HomeLayout.Kind, at location: CGPoint) -> HomeLayout.Card? {
        let rowPitch = Self.rowHeight + Self.gap
        let y = location.y - gridTop
        guard pitch > 0, y > -Self.rowHeight / 2, y < CGFloat(HomeLayout.rows) * rowPitch,
              location.x > -Self.gap, location.x < contentWidth + Self.gap else { return nil }
        var card = HomeLayout.Card(kind: kind)
        card.column = min(max(0, Int((location.x / pitch - CGFloat(card.width) / 2).rounded())), HomeLayout.columns - card.width)
        card.row = min(max(0, Int(y / rowPitch)), HomeLayout.rows - card.height)
        // Tried on a copy: where the cards cannot make room, the outline shows the free cell it goes to instead.
        var layout = controller.homeLayout
        layout.insert(kind, column: card.column, row: card.row)
        return layout.cards.first { $0.kind == kind }
    }

    private func add(_ kind: HomeLayout.Kind) {
        withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) {
            controller.homeLayout.add(kind)
            droppedCard.wrappedValue = nil
            addedCard.wrappedValue = kind
            hoveredCard.wrappedValue = nil
        }
    }

    private var availableCards: [HomeLayout.Kind] { controller.availableHomeKinds }

    private static func addAreaHeight(gallery: Bool) -> CGFloat {
        gallery ? galleryHeaderHeight + 6 + galleryStripHeight : headerHeight
    }

    static func contentHeight(_ layout: HomeLayout, editing: Bool, gallery: Bool = false) -> CGFloat {
        let addControlsHeight = editing ? addAreaHeight(gallery: gallery) + gap : 0
        return addControlsHeight + gridHeight(layout, editing: editing) + bottomInset
    }

    private static func gridHeight(_ layout: HomeLayout, editing: Bool) -> CGFloat {
        guard !layout.cards.isEmpty || editing else { return rowHeight }
        let rows = editing ? HomeLayout.rows : layout.occupiedRows
        return CGFloat(rows) * (rowHeight + gap) - gap
    }

    private func grid(width: CGFloat) -> some View {
        let pitch = (width + Self.gap) / CGFloat(HomeLayout.columns)
        return ZStack(alignment: .topLeading) {
            if isEditing {
                // Outline only the free cells, so empty slots read as drop targets and cards stay clean.
                let covered = Set(controller.homeLayout.cards.filter { $0.kind != drag?.target.kind }.flatMap { card in
                    (card.row..<card.row + card.height).flatMap { row in
                        (card.column..<card.column + card.width).map { row * HomeLayout.columns + $0 }
                    }
                })
                Canvas { context, size in
                    for row in 0..<HomeLayout.rows {
                        for column in 0..<HomeLayout.columns where !covered.contains(row * HomeLayout.columns + column) {
                            let rect = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * (Self.rowHeight + Self.gap),
                                              width: max(0, pitch - Self.gap), height: Self.rowHeight)
                            context.stroke(Path(roundedRect: rect, cornerRadius: 8),
                                           with: .color(.white.opacity(0.13)), lineWidth: 1)
                        }
                    }
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                if let target = galleryDrag?.target {
                    let rect = frame(for: target, pitch: pitch)
                    RoundedRectangle(cornerRadius: 13)
                        .fill(controller.playbackTheme.accent.opacity(0.12))
                        .strokeBorder(controller.playbackTheme.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .allowsHitTesting(false)
                }
                if controller.homeLayout.cards.isEmpty && galleryDrag == nil {
                    Text(language.text("點選上方小工具或拖曳到這裡"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                }
                if let drag {
                    let target = frame(for: drag.target, pitch: pitch)
                    let tint = drag.fits ? controller.playbackTheme.accent : StatusTone.critical.tint
                    RoundedRectangle(cornerRadius: 13)
                        .fill(tint.opacity(drag.fits ? 0 : 0.12))
                        .strokeBorder(tint, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .overlay {
                            if !drag.fits {
                                Label(language.text("放不下"), systemImage: "xmark")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(tint)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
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
                .transition(.asymmetric(insertion: droppedCard.wrappedValue == card.kind ? .identity : .opacity, removal: .opacity))
                .zIndex(activeDrag != nil || hoveredCard.wrappedValue == card.kind ? 1 : 0)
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
        let isActive = (drag?.target.kind ?? hoveredCard.wrappedValue ?? addedCard.wrappedValue) == card.kind
        return cardContent(card)
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(.white.opacity(0.38), lineWidth: 1)
                    .opacity(isActive ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .gesture(cardGesture(card, pitch: pitch, resizes: false))
            .overlay(alignment: .topTrailing) {
                editButton("minus.circle.fill", label: language.format("移除%@", language.text(card.kind.title))) {
                    withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) {
                        controller.homeLayout.remove(card.kind)
                        hoveredCard.wrappedValue = nil
                    }
                }
                .opacity(isActive ? 1 : 0.45)
                .padding(2)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 25, height: 25)
                    .hoverHighlight(Capsule(), resting: 0.06, hover: 0.14)
                    .gesture(cardGesture(card, pitch: pitch, resizes: true))
                    .opacity(isActive ? 1 : 0.45)
                    .padding(2)
                    .help(language.text("拖曳調整大小"))
                    .accessibilityHidden(true)
            }
            .onHover { inside in
                if inside {
                    hoveredCard.wrappedValue = card.kind
                    addedCard.wrappedValue = nil
                } else if hoveredCard.wrappedValue == card.kind {
                    hoveredCard.wrappedValue = nil
                }
            }
            .animation(animatesHover ? .easeOut(duration: 0.12) : nil, value: isActive)
            .contextMenu {
                // Each move is offered only when the other cards can make room for it.
                menuButton("往左移", shifted(card, columns: -1))
                menuButton("往右移", shifted(card, columns: 1))
                menuButton("往上移", shifted(card, rows: -1))
                menuButton("往下移", shifted(card, rows: 1))
                menuButton("加寬", resized(card, columns: 1))
                menuButton("縮窄", resized(card, columns: -1))
                menuButton("加高", resized(card, rows: 1))
                menuButton("縮短", resized(card, rows: -1))
            }
    }

    private func cardGesture(_ card: HomeLayout.Card, pitch: CGFloat, resizes: Bool) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("homeGrid"))
            .updating($isDraggingCard) { _, state, _ in state = true }
            .onChanged { value in
                cardDrag.wrappedValue = dragPreview(card, pitch: pitch, translation: value.translation, resizes: resizes)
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
            rect.size.width = min(max(rect.width + translation.width, CGFloat(card.kind.minimumWidth) * pitch - Self.gap),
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
        return CardDrag(target: target, frame: rect, fits: canPlace(target))
    }

    private func shifted(_ card: HomeLayout.Card, columns: Int = 0, rows: Int = 0) -> HomeLayout.Card {
        var target = card
        target.column += columns
        target.row += rows
        return target
    }

    private func resized(_ card: HomeLayout.Card, columns: Int = 0, rows: Int = 0) -> HomeLayout.Card {
        var target = card
        target.width += columns
        target.height += rows
        return target
    }

    private func menuButton(_ title: String, _ target: HomeLayout.Card) -> some View {
        Button(language.text(title)) { commit(target) }
            .disabled(!canPlace(target))
    }

    /// Tries the move on a copy, so a target that cannot fit is shown before it is dropped.
    private func canPlace(_ target: HomeLayout.Card) -> Bool {
        var layout = controller.homeLayout
        return layout.place(target)
    }

    private func commit(_ target: HomeLayout.Card) {
        var placed = false
        withAnimation(animatesHover ? .easeOut(duration: 0.16) : nil) {
            placed = controller.homeLayout.place(target)
            cardDrag.wrappedValue = nil
        }
        // The card returns to its place; a tap on a Force Touch trackpad says the drop was refused.
        if !placed { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
    }

    private func editButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 25, height: 25)
                .hoverHighlight(Capsule(), resting: 0.06, hover: 0.14)
        }
        .buttonStyle(.press)
        .help(label)
        .accessibilityLabel(label)
    }

    private func cardContent(_ card: HomeLayout.Card, preview: Bool = false) -> some View {
        let tone = tone(for: card.kind)
        let shape = RoundedRectangle(cornerRadius: 13)
        let interactive = !isEditing && !preview
        let page = Self.page(for: card.kind)
        // A card with no page acts on a click itself: keeping awake switches on or off.
        let navigable = interactive && page != nil
        return Group {
            if card.kind == .music {
                musicCard
            } else if card.kind == .codex {
                codexCard
            } else if card.kind == .timer {
                HomeTimerCard(controller: controller, card: card, interactive: !isEditing && !preview)
            } else if card.kind == .calendar {
                HomeCalendarCard(controller: controller, card: card, interactive: !isEditing && !preview)
            } else if card.kind == .fans {
                HomeFanCard(control: controller.fanControl, fans: status.snapshot?.fans ?? [], card: card, language: language)
                    .allowsHitTesting(interactive)
            } else if card.kind == .keepAwake {
                HomeKeepAwakeCard(keepAwake: controller.keepAwake, card: card, language: language)
                    .allowsHitTesting(interactive)
            } else {
                HomeMetricCard(card: card, snapshot: status.snapshot, history: status.history, tone: tone,
                               title: card.kind == .disk ? language.text("磁碟可用空間") : language.text(card.kind.title),
                               value: value(for: card.kind), fraction: fraction(for: card.kind), language: language)
            }
        }
        .padding(.horizontal, 8)
        // Leave the column under the remove and resize buttons free while editing.
        .padding(.trailing, isEditing && !preview ? 22 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            // An opaque base keeps the edit grid from showing through the tinted card.
            let pageTint: Color? = switch card.kind {
            case .timer: NotchTimerView.tint
            case .calendar: NotchCalendarView.tint
            case .keepAwake: CompactKeepAwakeButton.tint
            default: nil
            }
            let fill = pageTint.map { $0.opacity(0.08) } ?? tone.cardFill
            let border = pageTint.map { $0.opacity(0.18) } ?? tone.cardBorder
            if card.kind == .music, let backdrop = controller.lyrics.backdrop {
                Color.black
                    .overlay { Image(decorative: backdrop, scale: 1).resizable().interpolation(.high).scaledToFill() }
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(.white.opacity(0.12)) }
            } else if controller.backgroundTheme.isNeutral, !isEditing, !tone.isAlert {
                shape.fill(.white.opacity(0.09))
            } else {
                shape.fill(.black)
                    .overlay { shape.fill(fill) }
                    .overlay { shape.strokeBorder(border) }
            }
        }
        // Content that outgrows a small card must not draw over its neighbour.
        .clipShape(shape)
        .contentShape(shape)
        // Outside editing, a click that no control inside takes opens the card's page instead of
        // falling through to the panel, which would collapse it.
        .hoverHighlight(shape, hover: 0.05, onTop: true, isActive: interactive)
        .gesture(TapGesture().onEnded {
            if let page { controller.open(page) } else { HomeKeepAwakeCard.toggle(controller.keepAwake) }
        }, including: interactive ? .all : .subviews)
        // VoiceOver's press does what a click does; the tap gesture alone does not answer it.
        .accessibilityAction {
            guard interactive else { return }
            if let page { controller.open(page) } else { HomeKeepAwakeCard.toggle(controller.keepAwake) }
        }
        .accessibilityAddTraits(interactive && ((card.kind.isSystem && card.kind != .fans) || card.kind == .codex || page == nil) ? .isButton : [])
        .accessibilityActions {
            if let page, navigable {
                Button(language.text(page.title)) { controller.open(page) }
            } else if interactive, page == nil {
                Button(language.text(controller.keepAwake.isOn ? "關閉" : "保持喚醒")) {
                    HomeKeepAwakeCard.toggle(controller.keepAwake)
                }
            }
        }
    }

    /// The page a Home card opens when clicked.
    private static func page(for kind: HomeLayout.Kind) -> NotchTab? {
        switch kind {
        case .keepAwake: nil
        case .music: .music
        case .codex: .aiUsage
        case .timer: .timer
        case .calendar: .calendar
        case .cpu, .memory, .battery, .thermal, .disk, .network, .fans: .status
        }
    }

    private var musicCard: some View {
        GeometryReader { geometry in
            let playback = controller.lyrics
            let track = playback.track
            let showsTransport = track != nil && geometry.size.height >= 106
            let showsInlineTransport = track != nil && !showsTransport && geometry.size.width >= 280
            let showsPlayButton = track != nil && geometry.size.width >= 115
            let isPlaying = track?.playing == true
            let accent = track == nil ? StatusTone.unavailable.tint : controller.playbackTheme.accent
            let artworkSize: CGFloat = showsTransport && geometry.size.height >= 150 ? 44 : 27

            if geometry.size.width < Self.narrowCardWidth {
                // One column: the artwork, centred, with play or pause under it on taller cards.
                VStack(spacing: 8) {
                    cardArtwork(size: 27, accent: accent)
                    .accessibilityLabel(track?.title ?? language.text("未播放"))
                    if track != nil, geometry.size.height >= 96 {
                        playButton(accent: accent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if track == nil && geometry.size.height >= 100 {
                // Nothing playing on a tall card: a centred placeholder instead of one small line.
                VStack(spacing: 6) {
                    Image(systemName: "music.note")
                        .font(.system(size: geometry.size.height >= 160 ? 26 : 20, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: geometry.size.height >= 160 ? 54 : 42, height: geometry.size.height >= 160 ? 54 : 42)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
                        .accessibilityHidden(true)
                    Text(language.text("未播放"))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    if geometry.size.width >= 170 {
                        Text(language.text("在音樂 App 開始播放"))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 6) {
                    HStack(spacing: 7) {
                        cardArtwork(size: artworkSize, accent: accent)
                        .accessibilityHidden(true)
                        cardLabels(title: track?.artist.flatMap { $0.isEmpty ? nil : $0 } ?? language.text("音樂"),
                                   value: track?.title ?? language.text("未播放"), tone: .unavailable)
                        Spacer(minLength: 0)
                        if showsInlineTransport {
                            PlaybackControls(playback: playback, accent: accent, isPlaying: isPlaying, buttonHeight: 22, language: language)
                                .frame(width: 104)
                        } else if showsPlayButton && !showsTransport {
                            playButton(accent: accent)
                        }
                    }
                    if (showsTransport || showsInlineTransport), let duration = track?.duration, duration > 0 {
                        SteadyTimeline(every: 0.25, paused: !isPlaying || !controller.isPanelInSight) { date in
                            PlaybackProgress(playback: playback, accent: accent,
                                             position: playback.position(at: date), duration: duration,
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
        }
        // Keep the real layout while editing so sizes can be judged, but leave clicks to the edit gestures.
        .allowsHitTesting(!isEditing)
        .accessibilityElement(children: .contain)
    }

    private func cardArtwork(size: CGFloat, accent: Color) -> some View {
        Group {
            if let artwork = controller.lyrics.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)
            }
        }
        .frame(width: size, height: size)
        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func playButton(accent: Color) -> some View {
        let isPlaying = controller.lyrics.track?.playing == true
        return Button {
            controller.lyrics.send(.toggle)
        } label: {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.text(isPlaying ? "暫停" : "播放"))
        .foregroundStyle(accent)
    }

    /// One service's readings on the Home AI card.
    private struct AIEntry {
        let source: NotchNotice.Source
        let windows: [AIUsageWindow]
        /// When this service's readings last arrived.
        let updatedAt: Date?
    }

    /// One reading, labelled with its service when the card lists more than one.
    private struct AIReading {
        let entry: AIEntry
        let window: AIUsageWindow
    }

    private func aiEntries(now: Date) -> [AIEntry] {
        var entries: [AIEntry] = []
        if controller.homeShowsCodex {
            entries.append(AIEntry(source: .codex, windows: controller.codexSnapshot?.windows ?? [],
                                   updatedAt: controller.codexUsageUpdatedAt))
        }
        if controller.homeShowsClaude, let claude = controller.claudeUsage {
            entries.append(AIEntry(source: .claude, windows: claude.windows.filter { !$0.isExpired(at: now) },
                                   updatedAt: claude.updatedAt))
        }
        return entries
    }

    // One card covers every service. Small cards show the focused limit, wide cards show every
    // reading, and taller cards add bars and reset times.
    private var codexCard: some View {
        GeometryReader { geometry in
            let format = CodexUsageFormat(language: language)
            let height = geometry.size.height
            let width = geometry.size.width
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let entries = aiEntries(now: context.date)
                let readings = entries.flatMap { entry in entry.windows.map { AIReading(entry: entry, window: $0) } }
                let services = Set(readings.map(\.entry.source))
                let labelsService = services.count > 1
                // The reading a small card shows: the chosen service, unless a limit is about to run out.
                let focused = controller.homeAIFocus.lead(readings, lastUsed: controller.aiLastUsed,
                                                          source: \.entry.source, usedPercent: \.window.usedPercent)
                let tone = StatusTone.codex(focused?.window.usedPercent)
                let lead = focused?.entry ?? entries.first
                let title = services.count == 1 ? (lead?.source.fullName ?? "") : language.text("AI 額度")
                Group {
                    if width < Self.narrowCardWidth {
                        // One column: the focused limit's share left under the glyph, shrinking
                        // beside the edit buttons, or the icon alone when even that is too narrow.
                        NarrowCard(width: width) {
                            let base = (services.count == 1 ? lead?.source.usageTint : nil) ?? NotchAIUsageView.tint
                            Image(systemName: (services.count == 1 ? lead?.source.usageIcon : nil) ?? HomeLayout.Kind.codex.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(tone.isAlert ? tone.tint : base)
                                .accessibilityHidden(true)
                            Text(verbatim: focused.map { format.percent(format.remaining($0.window)) } ?? "—")
                                .narrowReading()
                                .foregroundStyle(tone.valueColor)
                                .accessibilityLabel(title)
                        } icon: {
                            aiIcon(services.count == 1 ? lead : nil, tone: tone)
                        }
                    } else if readings.isEmpty {
                        HStack(spacing: 7) {
                            aiIcon(lead, tone: .unavailable)
                            cardLabels(title: lead?.source.fullName ?? language.text("AI 額度"),
                                       value: lead.map(statusText) ?? "—", tone: .unavailable)
                        }
                    } else if height >= 105, width >= 100 {
                        VStack(alignment: .leading, spacing: height >= 160 ? 10 : 7) {
                            HStack(spacing: 7) {
                                aiIcon(services.count == 1 ? lead : nil, tone: tone)
                                Text(verbatim: title)
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.72))
                                if services == [.codex], width >= 180, let plan = controller.codexSnapshot?.account?.planType {
                                    Text(verbatim: format.plan(plan))
                                        .font(.system(size: 9, weight: .bold, design: .rounded))
                                        .foregroundStyle(NotchAIUsageView.tint)
                                        .padding(.horizontal, 5)
                                        .frame(height: 15)
                                        .background(NotchAIUsageView.tint.opacity(0.14), in: Capsule())
                                }
                                // The newest reading among the listed services, so the card shows how fresh it is.
                                if let updated = entries.filter({ !$0.windows.isEmpty }).compactMap(\.updatedAt).max() {
                                    Spacer(minLength: 4)
                                    Text(verbatim: updatedLabel(updated, now: context.date))
                                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.5))
                                        .lineLimit(1)
                                        .help(language.format("上次更新 %@", format.date(updated)))
                                        .accessibilityLabel(language.format("上次更新 %@", format.relative(updated, now: context.date)))
                                }
                            }
                            if readings.count == 1, let reading = readings.first {
                                // One limit on a tall card: lead with the percentage, then the meter and reset time.
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    Text(verbatim: format.percent(format.remaining(reading.window)))
                                        .font(.system(size: height >= 160 ? 30 : 24, weight: .semibold, design: .rounded)
                                            .monospacedDigit())
                                        .foregroundStyle(StatusTone.codex(reading.window.usedPercent).valueColor)
                                    Text(verbatim: format.shortTitle(reading.window) + " · " + language.text("剩餘"))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                codexMeter(reading.window, format: format)
                                if let reset = format.reset(reading.window, now: context.date) {
                                    Text(verbatim: reset)
                                        .font(.system(size: 9).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            } else {
                                // List as many readings as the height holds: the focused service first,
                                // then the tightest.
                                let showsReset = height >= 160
                                let spacing: CGFloat = height >= 160 ? 10 : 7
                                let rowHeight: CGFloat = showsReset ? 36 : 22
                                let fitting = max(1, Int((height - 18 - 15 + 1) / (rowHeight + spacing)))
                                let listed = Array(readings.sorted {
                                    let first = $0.entry.source == focused?.entry.source
                                    let second = $1.entry.source == focused?.entry.source
                                    return first != second ? first : $0.window.usedPercent > $1.window.usedPercent
                                }.prefix(fitting))
                                ForEach(listed.indices, id: \.self) { index in
                                    codexWindowRow(listed[index], labelsService: labelsService, format: format,
                                                   showsReset: showsReset, now: context.date)
                                }
                            }
                        }
                        .padding(.vertical, 9)
                        .frame(maxHeight: .infinity, alignment: .top)
                    } else if width >= 30 + CGFloat(readings.count) * 80, height >= 44 {
                        // One row: each reading gets its value and meter; four or more columns add the reset time.
                        // A narrow column with one reading per service names only the service, so the
                        // label is not cut to "Codex…".
                        let column = (width - 30) / CGFloat(readings.count)
                        let namesOnly = labelsService && column < 130 && readings.count == services.count
                        HStack(spacing: 10) {
                            aiIcon(services.count == 1 ? lead : nil, tone: tone)
                            ForEach(readings.indices, id: \.self) { index in
                                if index > 0 {
                                    Capsule().fill(.white.opacity(0.12)).frame(width: 1, height: 26)
                                }
                                codexWindowRow(readings[index], labelsService: labelsService, format: format,
                                               showsReset: width >= 270 && readings.count < 3, now: context.date,
                                               namesOnly: namesOnly)
                            }
                        }
                    } else {
                        let label = focused.map { $0.entry.source.name + " · " + format.shortTitle($0.window) }
                        let value = focused.map { format.percent(format.remaining($0.window)) } ?? "—"
                        // The roomiest form says the figure is what is left; narrower ones keep the figure alone.
                        let remainingValue = focused.map { language.format("剩餘 %@", format.percent(format.remaining($0.window))) }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 7) {
                                aiIcon(lead, tone: tone)
                                cardLabels(title: label ?? title, value: remainingValue ?? value, tone: tone)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            HStack(spacing: 7) {
                                aiIcon(lead, tone: tone)
                                cardLabels(title: label ?? title, value: value, tone: tone)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            HStack(spacing: 7) {
                                aiIcon(lead, tone: tone)
                                Text(verbatim: value)
                                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(tone.valueColor)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            aiIcon(lead, tone: tone)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(entries.isEmpty ? language.text("AI 額度") : entries.map { entry in
                    ([entry.source.fullName] + (entry.windows.isEmpty ? [statusText(entry)]
                        : entry.windows.map { format.accessibilitySummary($0, now: context.date) })).joined(separator: ", ")
                }.joined(separator: "; "))
            }
        }
    }

    /// A short relative time such as "3 min. ago"; the first minute reads "now".
    private func updatedLabel(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }

    /// The service's own icon when the card shows one service, or a shared gauge when it shows several.
    private func aiIcon(_ entry: AIEntry?, tone: StatusTone) -> some View {
        let base = entry?.source.usageTint ?? NotchAIUsageView.tint
        let tint = tone == .unavailable || !tone.isAlert ? base : tone.tint
        return CardIcon(name: entry?.source.usageIcon ?? HomeLayout.Kind.codex.icon, tint: tint, size: 13)
    }

    private func codexWindowRow(_ reading: AIReading, labelsService: Bool, format: CodexUsageFormat,
                                showsReset: Bool, now: Date, namesOnly: Bool = false) -> some View {
        let window = reading.window
        let tone = StatusTone.codex(window.usedPercent)
        let label = namesOnly ? reading.entry.source.name
            : (labelsService ? reading.entry.source.name + " " : "") + format.shortTitle(window)
        let percent = format.percent(format.remaining(window))
        func line(_ value: String) -> some View {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: label)
                    .cardTitle()
                    .fixedSize()
                Spacer(minLength: 4)
                Text(verbatim: value)
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone.valueColor)
                    .fixedSize()
            }
        }
        return VStack(alignment: .leading, spacing: 3) {
            // The label stays whole: a narrow column drops the word 剩餘 before cutting the label.
            ViewThatFits(in: .horizontal) {
                line(language.format("剩餘 %@", percent))
                line(percent)
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: label)
                        .cardTitle()
                    Spacer(minLength: 4)
                    Text(verbatim: percent)
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(tone.valueColor)
                        .layoutPriority(1)
                }
            }
            codexMeter(window, format: format)
            if showsReset, let reset = format.reset(window, now: now) {
                Text(verbatim: reset)
                    .font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// Fills with what is left, like the battery bar, so it empties as the limit runs out.
    private func codexMeter(_ window: AIUsageWindow, format: CodexUsageFormat) -> some View {
        let tone = StatusTone.codex(window.usedPercent)
        return GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(tone.tint.gradient)
                    .frame(width: geometry.size.width * format.remaining(window) / 100)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    /// What to say for a service without a current reading. Claude Code is listed only once it has
    /// reported, so an empty one means every window it reported has reset.
    private func statusText(_ entry: AIEntry) -> String {
        entry.source == .codex ? codexStatus : language.text("讀值已過期")
    }

    private var codexStatus: String {
        if controller.isRefreshingCodexUsage { return language.text("查詢中") }
        return switch controller.codexUsage {
        case .idle: language.text("查詢中")
        case .executableNotFound: language.text("找不到 CLI")
        case .unavailable: language.text("無法取得")
        case .loaded: "—"
        }
    }

    private func cardLabels(title: String, value: String, tone: StatusTone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .cardTitle(tone)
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
        case .fans: return snapshot?.fans.isEmpty == false ? .normal : .unavailable
        case .codex:
            let codex = controller.homeShowsCodex ? controller.codexSnapshot?.windows ?? [] : []
            let claude = controller.homeShowsClaude ? controller.claudeUsage?.windows.filter { !$0.isExpired(at: .now) } ?? [] : []
            return .codex((codex + claude).map(\.usedPercent).max())
        case .music, .timer, .calendar, .keepAwake: return .unavailable
        }
    }

    private func fraction(for kind: HomeLayout.Kind) -> Double? {
        let snapshot = status.snapshot
        switch kind {
        case .cpu: return snapshot?.cpu
        case .memory: return snapshot?.memory?.usedFraction
        case .battery: return snapshot?.battery?.fraction
        case .disk: return snapshot?.disk?.freeFraction
        case .music, .thermal, .network, .fans, .codex, .timer, .calendar, .keepAwake: return nil
        }
    }

    private func value(for kind: HomeLayout.Kind) -> String {
        let snapshot = status.snapshot
        switch kind {
        case .cpu: return NotchStatusView.percent(snapshot?.cpu)
        case .memory: return snapshot?.memory.map(NotchStatusView.memoryValue) ?? "—"
        case .battery: return NotchStatusView.percent(snapshot?.battery?.fraction)
        case .thermal:
            return NotchStatusView.thermalValue(snapshot, language: language)
        case .disk: return snapshot?.disk.map { NotchStatusView.diskSpace($0.free) } ?? "—"
        case .music, .network, .fans, .codex, .timer, .calendar, .keepAwake: return "—"
        }
    }
}

struct HomeEditToggle: View {
    @ObservedObject var controller: NotchController
    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        let editing = controller.isEditingHome
        let accent = controller.playbackTheme.accent
        Button {
            controller.isEditingHome.toggle()
        } label: {
            Group {
                if editing {
                    // A stronger fill than Edit, with its key beside it: the one way out.
                    HStack(spacing: 5) {
                        Text(language.text("完成"))
                        Text(verbatim: "esc")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 4)
                            .frame(height: 15)
                            .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .hoverHighlight(Capsule(), tint: accent, resting: 0.2, hover: 0.14)
                } else {
                    Label(language.text("編輯"), systemImage: "slider.horizontal.3")
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .foregroundStyle(accent)
                        .hoverHighlight(Capsule(), tint: accent, resting: 0.09, hover: 0.14)
                }
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .fixedSize()
        }
        .buttonStyle(.press)
        .accessibilityLabel(editing ? language.text("完成") : language.text("編輯"))
    }
}
