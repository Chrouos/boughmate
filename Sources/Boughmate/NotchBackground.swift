import SwiftUI

enum NotchBackgroundTheme: String, CaseIterable {
    case classic, glass, wallpaper, transparent, snow

    /// Lets the desktop colour the panel, so pages and cards keep to neutral fills and one accent.
    var isNeutral: Bool { self == .wallpaper }

    var title: String {
        switch self {
        case .classic: "經典黑"
        case .glass: "霧面玻璃"
        case .wallpaper: "桌布玻璃"
        case .transparent: "透明面"
        case .snow: "微雪"
        }
    }
}

/// Fills the panel's outline with the chosen theme, open or collapsed.
struct NotchBackground<Outline: InsettableShape>: View {
    let theme: NotchBackgroundTheme
    let outline: Outline
    var animateSnow = false
    var isPreview = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The surface also defines the mouse target in the transparent notch window.
        surface
            .clipShape(outline)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var surface: some View {
        switch theme {
        case .classic:
            Color.black
        case .glass:
            ZStack {
                if reduceTransparency {
                    Color(white: 0.12)
                } else {
                    FrostedGlass(blendingMode: isPreview ? .withinWindow : .behindWindow)
                        .overlay(Color.black.opacity(0.42))
                }
                LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.20)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                outline.strokeBorder(.white.opacity(0.26), lineWidth: 0.75)
            }
        case .wallpaper:
            let tint = Color(red: 0.11, green: 0.11, blue: 0.12)
            if reduceTransparency {
                tint
            } else {
                FrostedGlass(blendingMode: isPreview ? .withinWindow : .behindWindow)
                    .overlay(tint.opacity(0.5))
            }
        case .transparent:
            Color.black.opacity(reduceTransparency ? 1 : 0.68)
        case .snow:
            LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.23),
                                    Color(red: 0.04, green: 0.07, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    if animateSnow && !reduceMotion {
                        SteadyTimeline(every: 1.0 / 15, paused: false) { date in
                            snow(at: date.timeIntervalSinceReferenceDate)
                        }
                    } else {
                        snow(at: 0)
                    }
                }
        }
    }

    private func snow(at time: TimeInterval) -> some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let columnWidth = 29.0
            let rowHeight = 46.0
            let rows = 10
            let repeatHeight = rowHeight * Double(rows)
            let columns = Int(ceil(size.width / (2 * columnWidth)))
            var flakesByOpacity = Array(repeating: Path(), count: 4)
            // Anchor the field at the top center so resizing only clips or reveals flakes.
            for column in -columns...columns {
                let columnX = size.width / 2 + Double(column) * columnWidth
                let columnSeed = column >= 0 ? 2 * column : -2 * column - 1
                let speed = Double(9 + columnSeed % 7)
                let fallOffset = (time * speed).truncatingRemainder(dividingBy: repeatHeight)
                let firstVisibleRow = Int(floor(-fallOffset / rowHeight))
                let lastVisibleRow = Int(floor((size.height + 3 - fallOffset) / rowHeight))
                for visibleRow in firstVisibleRow...lastVisibleRow {
                    let row = (visibleRow % rows + rows) % rows
                    let seed = Double(columnSeed * rows + row + 1)
                    let diameter = 1.6 + Double((columnSeed + row) % 3) * 0.55
                    let verticalScatter = (seed * 0.414214).truncatingRemainder(dividingBy: 1)
                    let y = (Double(visibleRow) + verticalScatter) * rowHeight + fallOffset
                    guard y > 0 && y < size.height + diameter else { continue }

                    let drift = 3 * sin(time * 0.5 + seed)
                    let x = columnX + 20 * ((seed * 0.618034).truncatingRemainder(dividingBy: 1) - 0.5) + drift
                    let flake = CGRect(x: x, y: y - diameter, width: diameter, height: diameter)
                    flakesByOpacity[(columnSeed + row) % flakesByOpacity.count].addEllipse(in: flake)
                }
            }
            for (index, path) in flakesByOpacity.enumerated() where !path.isEmpty {
                context.fill(path, with: .color(.white.opacity(0.38 + 0.08 * Double(index))))
            }
        }
    }
}

private struct FrostedGlass: NSViewRepresentable {
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = blendingMode
        view.appearance = NSAppearance(named: .darkAqua)
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
