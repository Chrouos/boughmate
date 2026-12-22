import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Files set down on the notch to pick up again somewhere else. The shelf remembers where each
/// file is, not a copy of it: a bookmark follows a file that is renamed or moved, and a file that
/// is deleted or put in the Trash leaves the shelf. Nothing watches the files; the shelf checks
/// them when its page is shown and when files are dragged out.
@MainActor
final class FileShelf: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: UUID
        var url: URL
        var bookmark: Data?

        var name: String { FileManager.default.displayName(atPath: url.path) }
    }

    private static let itemsKey = "shelf.items"

    @Published private(set) var items: [Item] = [] {
        didSet {
            guard items != oldValue else { return }
            save()
            if items.count != oldValue.count { onCountChange?() }
        }
    }
    /// Called when files arrive or leave, so the bar can show or drop the tray beside it.
    var onCountChange: (() -> Void)?
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let saved = defaults.array(forKey: Self.itemsKey) as? [[String: Any]] ?? []
        items = saved.compactMap { entry in
            guard let path = entry["path"] as? String else { return nil }
            return Item(id: UUID(), url: URL(fileURLWithPath: path), bookmark: entry["bookmark"] as? Data)
        }
        refresh()
    }

    var urls: [URL] { items.map(\.url) }

    /// "3 個檔案", with English's singular for one.
    func countTitle(language: SettingsLanguage) -> String {
        items.count == 1 ? language.text("1 個檔案") : language.format("%d 個檔案", items.count)
    }

    /// Adds the files not on the shelf yet, after the ones already there, and returns how many it added.
    @discardableResult
    func add(_ urls: [URL]) -> Int {
        var known = Set(items.map(\.url.standardizedFileURL.path))
        let added = urls.compactMap { url -> Item? in
            let file = url.standardizedFileURL
            guard file.isFileURL, FileManager.default.fileExists(atPath: file.path),
                  !Self.isInTrash(file), known.insert(file.path).inserted else { return nil }
            return Item(id: UUID(), url: file, bookmark: try? file.bookmarkData())
        }
        items += added
        return added.count
    }

    func remove(_ id: Item.ID) {
        items.removeAll { $0.id == id }
    }

    func removeAll() {
        items = []
    }

    /// Follows renamed and moved files, and drops those that are gone or in the Trash. Files on a
    /// disk that is not connected stay for when it comes back.
    func refresh() {
        items = items.compactMap { item in
            var item = item
            if let bookmark = item.bookmark {
                var isStale = false
                if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                      bookmarkDataIsStale: &isStale) {
                    item.url = url.standardizedFileURL
                    if isStale { item.bookmark = try? url.bookmarkData() }
                }
            }
            guard !Self.isGone(item.url), !Self.isInTrash(item.url) else { return nil }
            return item
        }
    }

    /// How long after a drop the shelf looks for the files, since Finder may still be moving them
    /// when the drag ends.
    static var settleDelay: Duration = .seconds(1)

    /// After a drag out of the panel: a file no longer where it was has been moved or thrown
    /// away, so it has been delivered and leaves the shelf. A copied file stays.
    func finishDrag(of dragged: [Item]) {
        Task { [weak self] in
            try? await Task.sleep(for: Self.settleDelay)
            guard let self else { return }
            let moved = Set(dragged.filter { Self.isGone($0.url) }.map(\.id))
            self.items.removeAll { moved.contains($0.id) }
            self.refresh()
        }
    }

    /// Opens the AirDrop window with the files.
    static func airDrop(_ urls: [URL]) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { return }
        NSApp.activate()
        service.perform(withItems: urls)
    }

    private static func isGone(_ url: URL) -> Bool {
        !FileManager.default.fileExists(atPath: url.path) && !isOnMissingDisk(url)
    }

    private static func isOnMissingDisk(_ url: URL) -> Bool {
        let parts = url.pathComponents
        return parts.count > 3 && parts[1] == "Volumes" &&
            !FileManager.default.fileExists(atPath: "/Volumes/" + parts[2])
    }

    private static func isInTrash(_ url: URL) -> Bool {
        url.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" }
    }

    private func save() {
        defaults.set(items.map { item -> [String: Any] in
            var entry: [String: Any] = ["path": item.url.path]
            if let bookmark = item.bookmark { entry["bookmark"] = bookmark }
            return entry
        }, forKey: Self.itemsKey)
    }
}

/// Reads file URLs from a drop. Each provider answers on its own queue, so the files are handed
/// over together on the main actor once all have answered.
enum FileDrop {
    static let types: [UTType] = [.fileURL]

    static func load(_ providers: [NSItemProvider], then deliver: @escaping @MainActor ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [Int: URL] = [:]
        for (index, provider) in providers.enumerated() where provider.canLoadObject(ofClass: URL.self) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url, url.isFileURL {
                    lock.lock()
                    urls[index] = url
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let ordered = urls.keys.sorted().compactMap { urls[$0] }
            MainActor.assumeIsolated { deliver(ordered) }
        }
    }
}

/// The page in App Manager: the files on the shelf, each to open, drag out or remove, or an
/// invitation to drop some when there are none.
struct NotchShelfView: View {
    @ObservedObject var shelf: FileShelf
    let language: SettingsLanguage
    /// A drag with files is over the panel.
    let isTargeted: Bool

    static let tint = Color(red: 0.8, green: 0.9, blue: 0.5)
    static let contentHeight: CGFloat = 132
    static let width: CGFloat = 488
    static let tileWidth: CGFloat = 72

    var body: some View {
        Group {
            if shelf.items.isEmpty {
                emptyShelf
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(shelf.items) { ShelfTile(item: $0, shelf: shelf, language: language) }
                        }
                        // A mouse wheel turns the row too, not only a trackpad's sideways swipe.
                        .background {
                            HomeGalleryWheelScroll()
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .frame(height: Self.contentHeight, alignment: .top)
        .foregroundStyle(.white)
        .onAppear(perform: shelf.refresh)
    }

    private var emptyShelf: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return VStack(spacing: 6) {
            Image(systemName: isTargeted ? "tray.and.arrow.down.fill" : "tray")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Self.tint)
                .accessibilityHidden(true)
            Text(language.text(isTargeted ? "放開就暫放在這裡" : "把檔案拖到瀏海暫放"))
                .font(.system(size: 13, weight: .semibold))
            Text(language.text("之後再拖到別的資料夾或 App。檔案留在原處，這裡只記住位置。"))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Self.tint.opacity(isTargeted ? 0.14 : 0.05)))
        .overlay {
            shape.strokeBorder(Self.tint.opacity(isTargeted ? 0.7 : 0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            // The count doubles as a handle: dragging it takes every file at once.
            Label(shelf.countTitle(language: language), systemImage: "square.stack.3d.up.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isTargeted ? Self.tint : .white.opacity(0.85))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Self.tint.opacity(isTargeted ? 0.24 : 0.12), in: Capsule())
                .overlay {
                    ShelfDragSource(items: { shelf.items }, onEnd: shelf.finishDrag(of:))
                }
                .help(language.text("拖曳可一次拿走全部"))
                .accessibilityLabel(shelf.countTitle(language: language))
            Spacer(minLength: 0)
            headerButton("AirDrop", icon: "airplayaudio") { FileShelf.airDrop(shelf.urls) }
            headerButton(language.text("全部清除"), icon: "xmark") { shelf.removeAll() }
        }
    }

    private func headerButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .hoverHighlight(Capsule(), resting: 0.07)
                .foregroundStyle(.white.opacity(0.82))
        }
        .buttonStyle(.plain)
        .help(title)
    }
}

/// One file: its thumbnail and name. A click opens it, a drag takes it out of the panel, and the
/// cross that shows on hover takes it off the shelf.
private struct ShelfTile: View {
    let item: FileShelf.Item
    @ObservedObject var shelf: FileShelf
    let language: SettingsLanguage
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias HoverState = State<Bool>
    @HoverState private var hovering = false

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(item: FileShelf.Item, shelf: FileShelf, language: SettingsLanguage) {
        self.item = item
        _shelf = ObservedObject(wrappedValue: shelf)
        self.language = language
    }

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 12)
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 5) {
                ShelfThumbnail(url: item.url, size: 44)
                Text(verbatim: item.name)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.top, 6)
            .padding(.horizontal, 4)
            .frame(width: NotchShelfView.tileWidth, height: 84)
            .background(tile.fill(.white.opacity(hovering ? 0.1 : 0.04)))
            .overlay {
                ShelfDragSource(items: { [item] }, onEnd: shelf.finishDrag(of:),
                                onClick: { NSWorkspace.shared.open(item.url) },
                                onHover: { hovering = $0 }, menu: menu)
            }
            if hovering {
                Button { shelf.remove(item.id) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(.black.opacity(0.75), in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.25)) }
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
                .padding(3)
                .help(language.text("從暫存區移除"))
            }
        }
        .help(item.url.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { NSWorkspace.shared.open(item.url) }
        .accessibilityAction(named: language.text("在 Finder 中顯示")) { reveal() }
        .accessibilityAction(named: language.text("從暫存區移除")) { shelf.remove(item.id) }
    }

    private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionItem(language.text("打開")) { NSWorkspace.shared.open(item.url) })
        menu.addItem(ActionItem(language.text("在 Finder 中顯示")) { reveal() })
        menu.addItem(ActionItem("AirDrop") { FileShelf.airDrop([item.url]) })
        menu.addItem(.separator())
        menu.addItem(ActionItem(language.text("從暫存區移除")) { [shelf, id = item.id] in shelf.remove(id) })
        return menu
    }
}

/// The file's Quick Look thumbnail, or its Finder icon until the thumbnail is ready or when the
/// file has none. Made only while the page is on screen.
private struct ShelfThumbnail: View {
    let url: URL
    let size: CGFloat
    // Use the property wrapper with the Command Line Tools SDK.
    private typealias ImageState = State<NSImage?>
    @ImageState private var thumbnail: NSImage?

    init(url: URL, size: CGFloat) {
        self.url = url
        self.size = size
    }

    var body: some View {
        Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
            .task(id: url) {
                let scale = NSScreen.main?.backingScaleFactor ?? 2
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                                           scale: scale, representationTypes: .thumbnail)
                let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
                if !Task.isCancelled { thumbnail = image }
            }
    }
}

/// The tray left of the collapsed bar while files are on the shelf. A click opens the shelf, and
/// a drag takes every file out without opening it.
struct CompactShelfButton: View {
    @ObservedObject var shelf: FileShelf
    let language: SettingsLanguage
    let diameter: CGFloat
    let action: () -> Void

    var body: some View {
        let label = language.format("暫存 %@，按一下打開，拖曳可一次拿走全部", shelf.countTitle(language: language))
        ZStack {
            Circle().fill(NotchShelfView.tint.opacity(0.22))
            Image(systemName: "tray.full.fill")
                .font(.system(size: diameter * 0.32, weight: .semibold))
                .foregroundStyle(NotchShelfView.tint)
        }
        .compactCircle(diameter)
        .overlay {
            ShelfDragSource(items: { shelf.items }, onEnd: shelf.finishDrag(of:), onClick: action)
        }
        .help(label)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

/// Turns a press into a click, or a drag that carries files out of the panel. SwiftUI's own drag
/// carries one item and never says where it went; this one carries any number and reports back,
/// so a file moved elsewhere can leave the shelf.
struct ShelfDragSource: NSViewRepresentable {
    let items: () -> [FileShelf.Item]
    let onEnd: ([FileShelf.Item]) -> Void
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var menu: (() -> NSMenu)?

    func makeNSView(context: Context) -> ShelfDragView { ShelfDragView() }

    func updateNSView(_ view: ShelfDragView, context: Context) {
        view.source = self
    }
}

final class ShelfDragView: NSView, NSDraggingSource {
    var source: ShelfDragSource?
    private var press: NSEvent?
    private var dragged: [FileShelf.Item] = []
    /// How far the pointer travels before a press becomes a drag.
    private static let dragThreshold: CGFloat = 4

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func isAccessibilityElement() -> Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { source?.onHover?(true) }
    override func mouseExited(with event: NSEvent) { source?.onHover?(false) }

    override func mouseDown(with event: NSEvent) { press = event }

    override func mouseDragged(with event: NSEvent) {
        guard let press, let source else { return }
        let start = press.locationInWindow, now = event.locationInWindow
        guard hypot(now.x - start.x, now.y - start.y) >= Self.dragThreshold else { return }
        self.press = nil
        dragged = source.items()
        guard !dragged.isEmpty else { return }
        let point = convert(start, from: nil)
        let side: CGFloat = 48
        let items = dragged.enumerated().map { index, item in
            let dragItem = NSDraggingItem(pasteboardWriter: item.url as NSURL)
            let offset = CGFloat(min(index, 4)) * 5
            dragItem.setDraggingFrame(NSRect(x: point.x - side / 2 + offset, y: point.y - side / 2 - offset,
                                             width: side, height: side),
                                      contents: NSWorkspace.shared.icon(forFile: item.url.path))
            return dragItem
        }
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .pile
    }

    override func mouseUp(with event: NSEvent) {
        guard press != nil else { return }
        press = nil
        source?.onClick?()
    }

    override func menu(for event: NSEvent) -> NSMenu? { source?.menu?() }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Elsewhere the file goes as from Finder: moved on the same disk, copied to another, or
        // thrown in the Trash. Back on the panel it only lands on the shelf again.
        context == .outsideApplication ? [.copy, .move, .link, .generic, .delete] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let items = dragged
        dragged = []
        guard !operation.isEmpty else { return }
        source?.onEnd(items)
    }
}
