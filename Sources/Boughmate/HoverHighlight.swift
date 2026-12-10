import SwiftUI

private struct PanelMotionKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False when motion is off in Boughmate; the panel sets it so controls deep inside it need
    /// no controller to know.
    var allowsPanelMotion: Bool {
        get { self[PanelMotionKey.self] }
        set { self[PanelMotionKey.self] = newValue }
    }
}

/// The panel's one hover response: a slightly lighter fill in the control's own shape. The
/// resting fill is drawn here too, so a control keeps its look and only gains the highlight.
/// Cards with an opaque background put the highlight on top instead.
struct HoverHighlight<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color = .white
    var restingOpacity = 0.0
    var hoverOpacity = 0.12
    var onTop = false
    var isActive = true

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.allowsPanelMotion) private var allowsMotion
    private var hover = State(wrappedValue: false)

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(shape: S, tint: Color = .white, restingOpacity: Double = 0, hoverOpacity: Double = 0.12,
         onTop: Bool = false, isActive: Bool = true) {
        self.shape = shape
        self.tint = tint
        self.restingOpacity = restingOpacity
        self.hoverOpacity = hoverOpacity
        self.onTop = onTop
        self.isActive = isActive
    }

    func body(content: Content) -> some View {
        let highlighted = isActive && isEnabled && hover.wrappedValue
        let highlight = shape.fill(tint.opacity(hoverOpacity))
            .opacity(highlighted ? 1 : 0)
            .animation(!reduceMotion && allowsMotion ? .easeOut(duration: 0.12) : nil, value: highlighted)
            .allowsHitTesting(false)
        content
            .background {
                shape.fill(tint.opacity(restingOpacity))
                    .overlay { if !onTop { highlight } }
            }
            .overlay { if onTop { highlight } }
            .contentShape(shape)
            .onHover { hover.wrappedValue = $0 }
    }
}

extension View {
    func hoverHighlight<S: Shape>(_ shape: S, tint: Color = .white, resting: Double = 0, hover: Double = 0.12,
                                  onTop: Bool = false, isActive: Bool = true) -> some View {
        modifier(HoverHighlight(shape: shape, tint: tint, restingOpacity: resting, hoverOpacity: hover,
                                onTop: onTop, isActive: isActive))
    }
}
