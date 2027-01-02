import AppKit
import SwiftUI

/// Renders every home card at every grid size to PNG contact sheets for visual review.
/// Run with `bash Tests/run.sh CardSizesPreview`; set BOUGHMATE_PREVIEW_DIR to choose the output folder.
@main
enum CardSizesPreview {
    @MainActor
    static func main() async throws {
        let suite = "Boughmate.preview." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BOUGHMATE_PREVIEW_DIR"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("boughmate-cards").path)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        NSApplication.shared.setActivationPolicy(.accessory)
        defaults.set(true, forKey: "onboarding.completed")
        let controller = NotchController(defaults: defaults)
        controller.devServers.scan = { [] }
        controller.motion = .off
        let status = SystemStatus()
        status.setActive(true, includesStorageAndNetwork: true, includesFans: true, includesTemperature: true)
        defer { status.setActive(false) }
        try await Task.sleep(for: .seconds(12))
        await controller.refreshCodexUsage()

        let kinds = HomeLayout.Kind.allCases
        for editing in [false, true] {
            controller.isEditingHome = editing
            for height in 1...HomeLayout.maximumHeight {
                for width in 1...HomeLayout.columns {
                    let kinds = kinds.filter { $0.minimumWidth <= width }
                    let perRow = HomeLayout.columns / width
                    let perPage = perRow * (HomeLayout.rows / height)
                    for (page, start) in stride(from: 0, to: kinds.count, by: perPage).enumerated() {
                        let cards = kinds[start..<min(kinds.count, start + perPage)].enumerated().map { index, kind in
                            HomeLayout.Card(kind: kind, column: (index % perRow) * width,
                                            row: (index / perRow) * height, width: width, height: height)
                        }
                        controller.homeLayout = HomeLayout(cards: cards)
                        let view = NotchHomeView(controller: controller, status: status)
                            .frame(width: 488)
                            .padding(.top, 8)
                            .background(.black)
                            .environment(\.colorScheme, .dark)
                        let renderer = ImageRenderer(content: view)
                        renderer.scale = 2
                        let name = "\(editing ? "edit-" : "")\(width)x\(height)-\(page).png"
                        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: name])
                        }
                        try png.write(to: output.appendingPathComponent(name))
                        print("wrote \(name)")
                    }
                }
            }
        }
    }
}
