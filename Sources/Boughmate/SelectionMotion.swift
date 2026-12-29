import AppKit
import SwiftUI

enum SelectionMotion {
    /// How a selection travels to what was just clicked: fast, and settling without a wobble.
    static let slide = Animation.spring(response: 0.3, dampingFraction: 0.84)
    static let press = Animation.easeOut(duration: 0.08)
    static let release = Animation.spring(response: 0.28, dampingFraction: 0.62)
}

/// A control that gives a little under the pointer and springs back. Without motion it only dims.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View { Pressed(configuration: configuration, scale: scale) }

    private struct Pressed: View {
        let configuration: ButtonStyleConfiguration
        let scale: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.allowsPanelMotion) private var allowsMotion

        init(configuration: ButtonStyleConfiguration, scale: CGFloat) {
            self.configuration = configuration
            self.scale = scale
        }

        var body: some View {
            let moves = allowsMotion && !reduceMotion
            configuration.label
                .opacity(configuration.isPressed ? 0.8 : 1)
                .scaleEffect(configuration.isPressed && moves ? scale : 1)
                .animation(!moves ? nil : configuration.isPressed ? SelectionMotion.press : SelectionMotion.release,
                           value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    /// For cards, where the same share of a larger size would look like a lurch.
    static var pressCard: PressStyle { PressStyle(scale: 0.98) }
}

/// A page of the window rises a little as it appears.
struct PageEntrance: ViewModifier {
    let moves: Bool
    private var hasEntered = State<Bool>(initialValue: false)

    init(moves: Bool) { self.moves = moves }

    func body(content: Content) -> some View {
        let isSettled = hasEntered.wrappedValue || !moves
        content
            .opacity(isSettled ? 1 : 0)
            .offset(y: isSettled ? 0 : 8)
            .onAppear { withAnimation(moves ? .easeOut(duration: 0.2) : nil) { hasEntered.wrappedValue = true } }
    }
}

/// The window's sidebar. The highlight slides to the row that was clicked and its icon bounces once;
/// the arrow keys move it at once, since they are pressed in runs.
struct WindowSidebar: View {
    @ObservedObject var controller: NotchController
    @Namespace private var highlight
    @FocusState private var isFocused: Bool
    private var clicks = State<[SettingsCategory: Int]>(initialValue: [:])

    init(controller: NotchController) { self.controller = controller }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var selection: SettingsCategory { controller.settingsCategory ?? .general }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                section(language.text("報告"), SettingsCategory.reports)
                section(language.text("設定"), SettingsCategory.settings).padding(.top, 14)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            // Only the sidebar moves with the selection. An animation around the change would also fade the pages through each other.
            .animation(controller.slidesToPage ? SelectionMotion.slide : nil, value: selection)
        }
        .scrollIndicators(.never)
        .background { SidebarMaterial().ignoresSafeArea() }
        .focusable(interactions: .edit)
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onMoveCommand { direction in
            let all = SettingsCategory.allCases, index = all.firstIndex(of: selection)!
            switch direction {
            case .up where index > 0: controller.turnPage(to: all[index - 1], slides: false)
            case .down where index < all.count - 1: controller.turnPage(to: all[index + 1], slides: false)
            default: break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("設定分類"))
    }

    private func section(_ title: String, _ items: [SettingsCategory]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 3)
                .accessibilityAddTraits(.isHeader)
            ForEach(items, content: row)
        }
    }

    private func row(_ item: SettingsCategory) -> some View {
        let isSelected = selection == item
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return Button {
            isFocused = true
            if controller.animatesWindow { clicks.wrappedValue[item, default: 0] += 1 }
            controller.turnPage(to: item)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: item.icon)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: clicks.wrappedValue[item, default: 0])
                    .frame(width: 22)
                Text(verbatim: language.text(item.title)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .fontWeight(isSelected ? .semibold : .regular)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background {
                if isSelected {
                    shape.fill(.primary.opacity(0.13)).matchedGeometryEffect(id: "selection", in: highlight)
                }
            }
            .hoverHighlight(shape, tint: .primary, hover: 0.06, isActive: !isSelected)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// A row of choices whose highlight slides to the one that was clicked.
struct SlidingPicker<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.allowsPanelMotion) private var allowsMotion

    init(_ title: String, options: [(value: Value, title: String)], selection: Binding<Value>) {
        self.title = title
        self.options = options
        _selection = selection
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(allowsMotion && !reduceMotion ? SelectionMotion.slide : nil) { selection = option.value }
                } label: {
                    Text(verbatim: option.title)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background {
                            if isSelected {
                                Capsule().fill(.primary.opacity(0.15)).matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .hoverHighlight(Capsule(), tint: .primary, hover: 0.07, isActive: !isSelected)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.quaternary.opacity(0.5), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
