import AppKit

/// The file shelf: which files it keeps, how it follows them on disk, and how a drag with files
/// opens and closes the panel.
@main
enum ShelfCheck {
    @MainActor
    static func main() async throws {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let files = FileManager.default
        let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: scratch) }
        func file(_ name: String) throws -> URL {
            let url = scratch.appendingPathComponent(name)
            try Data(name.utf8).write(to: url)
            return url
        }
        func wait(_ seconds: Double, until done: () -> Bool) async {
            for _ in 0..<Int(seconds * 40) where !done() { try? await Task.sleep(for: .milliseconds(25)) }
        }

        let report = try file("report.pdf"), photo = try file("photo.png"), notes = try file("notes.txt")
        let shelf = FileShelf(defaults: defaults)
        var countChanges = 0
        shelf.onCountChange = { countChanges += 1 }
        precondition(shelf.items.isEmpty, "a new shelf is empty")
        precondition(shelf.add([report, photo, report, scratch.appendingPathComponent("missing.txt")]) == 2,
                     "a file already on the shelf or missing from the disk is not added")
        precondition(shelf.add([URL(string: "https://example.com/a.txt")!]) == 0, "only files go on the shelf")
        precondition(shelf.urls.map(\.lastPathComponent) == ["report.pdf", "photo.png"], "files keep the order they came in")
        precondition(countChanges == 1, "one drop announces one change")
        precondition(shelf.countTitle(language: .english) == "2 files")
        shelf.remove(shelf.items[0].id)
        precondition(shelf.countTitle(language: .english) == "1 file", "one file reads in the singular")
        shelf.add([report, notes])

        let renamed = scratch.appendingPathComponent("photo-final.png")
        try files.moveItem(at: photo, to: renamed)
        let trash = scratch.appendingPathComponent(".Trash", isDirectory: true)
        try files.createDirectory(at: trash, withIntermediateDirectories: true)
        try files.moveItem(at: report, to: trash.appendingPathComponent("report.pdf"))
        let reopened = FileShelf(defaults: defaults)
        precondition(reopened.urls.map(\.lastPathComponent) == ["photo-final.png", "notes.txt"],
                     "a reopened shelf follows a renamed file and drops one in the Trash")
        precondition(reopened.add([trash.appendingPathComponent("report.pdf")]) == 0, "a file in the Trash is not added")

        try files.removeItem(at: notes)
        reopened.refresh()
        precondition(reopened.urls == [renamed.standardizedFileURL], "a deleted file leaves the shelf")

        // A file on a disk that is not connected waits for the disk to come back.
        let away = URL(fileURLWithPath: "/Volumes/Boughmate-\(UUID().uuidString)/away.txt")
        defaults.set((defaults.array(forKey: "shelf.items") ?? []) + [["path": away.path]], forKey: "shelf.items")
        let unplugged = FileShelf(defaults: defaults)
        precondition(unplugged.urls.contains(away), "ejecting a disk does not take its files off the shelf")
        unplugged.remove(unplugged.items.first { $0.url == away }!.id)
        let lost = URL(fileURLWithPath: "/Volumes").appendingPathComponent(
            try files.contentsOfDirectory(atPath: "/Volumes")[0]).appendingPathComponent("lost-\(UUID().uuidString).txt")
        defaults.set((defaults.array(forKey: "shelf.items") ?? []) + [["path": lost.path]], forKey: "shelf.items")
        precondition(!FileShelf(defaults: defaults).urls.contains(lost), "a file deleted from a connected disk leaves")

        // A drag out that moved the file delivers it; one that copied it leaves it on the shelf.
        FileShelf.settleDelay = .milliseconds(20)
        let copied = try file("copied.txt")
        reopened.add([copied])
        reopened.finishDrag(of: reopened.items.filter { $0.url.lastPathComponent == "copied.txt" })
        try await Task.sleep(for: .milliseconds(120))
        precondition(reopened.items.count == 2, "a copied file stays on the shelf")
        let moved = scratch.appendingPathComponent("elsewhere", isDirectory: true)
        try files.createDirectory(at: moved, withIntermediateDirectories: true)
        let dragged = reopened.items.filter { $0.url == renamed.standardizedFileURL }
        try files.moveItem(at: renamed, to: moved.appendingPathComponent("photo-final.png"))
        reopened.finishDrag(of: dragged)
        await wait(1) { reopened.items.count == 1 }
        precondition(reopened.urls.map(\.lastPathComponent) == ["copied.txt"], "a moved file has been delivered")
        reopened.removeAll()
        precondition(FileShelf(defaults: defaults).items.isEmpty, "clearing the shelf is saved")

        // The tray beside the collapsed bar.
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        controller.motion = .off
        precondition(controller.compactShelfEnabled, "the tray starts on")
        let bare = controller.compactDiscSpace
        controller.shelf.add([copied])
        precondition(controller.showsCompactShelf && controller.compactDiscSpace > bare, "files on the shelf bring the tray")
        controller.compactShelfEnabled = false
        precondition(!controller.showsCompactShelf && controller.compactDiscSpace == bare, "hiding the tray gives the space back")
        precondition(!NotchController(defaults: defaults).compactShelfEnabled, "hiding the tray is saved")
        controller.compactShelfEnabled = true
        controller.shelf.removeAll()
        precondition(controller.compactDiscSpace == bare, "an empty shelf has no tray")

        // A drag opens the shelf, and closes a panel it opened once it leaves or drops.
        precondition(NotchTab.apps.contains(.shelf) && !controller.pinnedApps.contains(.shelf),
                     "the shelf is in App Manager and not pinned at first")
        controller.selectedTab = .status
        controller.fileDragChanged(true)
        precondition(controller.isExpanded && controller.selectedTab == .shelf, "a drag over the bar opens the shelf")
        controller.fileDragChanged(false)
        controller.fileDragChanged(true)
        try await Task.sleep(for: .seconds(NotchController.fileDragExitDelay + 0.2))
        precondition(controller.isExpanded, "leaving for a moment while the panel resizes keeps it open")
        controller.fileDragChanged(false)
        await wait(2) { !controller.isExpanded }
        precondition(!controller.isExpanded && controller.selectedTab == .status,
                     "leaving without a drop closes the panel on the page it was on")

        controller.fileDragChanged(true)
        controller.receiveDroppedFiles([copied])
        precondition(!controller.isFileDragOver && controller.shelf.urls == [copied.standardizedFileURL],
                     "dropped files land on the shelf")
        try await Task.sleep(for: .seconds(NotchController.fileDropLinger / 2))
        precondition(controller.isExpanded, "the shelf stays open long enough to see the files land")
        await wait(2) { !controller.isExpanded }
        precondition(!controller.isExpanded && controller.selectedTab == .status, "then the panel closes again")

        controller.fileDragChanged(true)
        controller.toggle()
        controller.toggle()
        controller.fileDragChanged(false)
        try await Task.sleep(for: .seconds(NotchController.fileDragExitDelay + 0.2))
        precondition(controller.isExpanded && controller.selectedTab == .shelf,
                     "a panel opened by hand stays open when a drag leaves it")

        controller.selectedTab = .timer
        controller.fileDragChanged(true)
        precondition(controller.selectedTab == .shelf, "a drag over an open panel turns to the shelf")
        controller.fileDragChanged(false)
        try await Task.sleep(for: .seconds(NotchController.fileDragExitDelay + 0.2))
        precondition(controller.isExpanded, "and leaves it open, since the drag did not open it")

        // A bar tucked above the screen still opens for a drag that comes near. Its panel is never shown.
        // It goes to the screen the pointer is on.
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.screens.first {
            NSApplication.shared.setActivationPolicy(.prohibited)
            let tucked = NotchController(defaults: defaults)
            tucked.motion = .off
            tucked.hidesInFullScreen = false
            tucked.panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: true)
            tucked.selectedTab = .status
            tucked.autoHide = true
            tucked.updateAutoHide(pointer: NSPoint(x: -10_000, y: -10_000), immediate: true)
            precondition(tucked.isTucked && tucked.panel!.frame.minY >= screen.frame.maxY, "the bar is above the screen")
            let near = NSPoint(x: tucked.panel!.frame.midX, y: screen.frame.maxY - NotchController.fileDragApproachDepth + 10)
            tucked.fileDragMoved(to: NSPoint(x: near.x, y: near.y - 20))
            precondition(!tucked.isExpanded, "a drag further down leaves it alone")
            tucked.fileDragMoved(to: near)
            precondition(tucked.isExpanded && !tucked.isTucked && tucked.selectedTab == .shelf &&
                         tucked.panel!.frame.maxY == screen.frame.maxY, "a drag near a tucked bar opens the shelf on screen")
            tucked.toggle()
        }

        print("Shelf checks passed")
    }
}
