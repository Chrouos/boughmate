import SwiftUI

/// The fans on the Status page: how fast they run, a bar to hold them at a speed, and a button that
/// gives them back to macOS.
struct FanRow: View {
    @ObservedObject var control: FanControl
    let fans: [Fan]
    let language: SettingsLanguage

    static let height: CGFloat = 58
    @GestureState private var draggedLevel: Double?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        let tone = control.tone
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(language.text("風扇")).foregroundStyle(.white.opacity(0.72))
                } icon: {
                    Image(systemName: "fan").foregroundStyle(StatusTone.normal.tint)
                }
                .font(.system(size: 11, weight: .semibold))
                Text(verbatim: fans.reading(language: language))
                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
            }
            .frame(width: 104, alignment: .leading)
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 4) {
                FanBar(control: control, fans: fans, language: language, drag: $draggedLevel)
                FanCaption(control: control, draggedLevel: draggedLevel, language: language)
            }
            FanAutomaticButton(control: control, language: language)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.78)
        .padding(.horizontal, 11)
        .frame(height: Self.height)
        .background {
            shape.fill(tone.cardFill)
                .overlay { shape.strokeBorder(tone.cardBorder) }
        }
        // A near miss of the bar must not fall through to the panel and collapse it.
        .contentShape(shape)
        .onTapGesture {}
    }
}

/// The Home card. The smallest shows the speed; four columns or two rows add the bar, the button
/// and who sets the speed. A click beside them opens the Status page.
struct HomeFanCard: View {
    @ObservedObject var control: FanControl
    let fans: [Fan]
    let card: HomeLayout.Card
    let language: SettingsLanguage

    @GestureState private var draggedLevel: Double?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if card.height >= 2, size.height >= 96 {
                    VStack(alignment: .leading, spacing: 6) {
                        heading(valueSize: card.height >= 3 && size.width >= 150 ? 22 : 17)
                        Spacer(minLength: 0)
                        bar
                        HStack(spacing: 6) {
                            // The longest messages take a second line beside the button.
                            FanCaption(control: control, draggedLevel: draggedLevel, language: language, lines: 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            FanAutomaticButton(control: control, language: language)
                        }
                    }
                    .padding(.vertical, 9)
                } else if card.width >= 4, size.width >= 250 {
                    HStack(spacing: 10) {
                        heading(valueSize: 15).fixedSize()
                        VStack(alignment: .leading, spacing: 1) {
                            bar
                            FanCaption(control: control, draggedLevel: draggedLevel, language: language)
                        }
                        FanAutomaticButton(control: control, language: language)
                    }
                } else {
                    heading(valueSize: card.width >= 3 ? 17 : 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("風扇"))
        .accessibilityValue(fans.reading(language: language))
    }

    private var bar: some View {
        FanBar(control: control, fans: fans, language: language, drag: $draggedLevel)
    }

    /// The speed with its unit and title, without the title, then the icon alone.
    private func heading(valueSize: CGFloat) -> some View {
        let icon = CardIcon(name: "fan", tint: control.tone.tint)
        let speed = Text(verbatim: fans.reading(language: language))
            .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
            .fixedSize()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("風扇")).cardTitle(control.tone)
                    speed
                }
            }
            speed
            icon
        }
    }
}

// MARK: Shared by the row and the card

extension [Fan] {
    /// The fastest fan, since that is the one heard.
    func reading(language: SettingsLanguage) -> String {
        guard let fastest = map(\.speed).max() else { return "—" }
        return Int(fastest.rounded()).formatted(.number.locale(language.locale)) + " rpm"
    }
}

extension FanControl {
    var tone: StatusTone { note == nil || note == .authorizing ? .normal : .warning }
}

/// Who sets the speed, or what went wrong. While the bar is dragged, the speed it would hold.
private struct FanCaption: View {
    @ObservedObject var control: FanControl
    let draggedLevel: Double?
    let language: SettingsLanguage
    var lines = 1

    var body: some View {
        let tone = control.tone
        Text(text)
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
            .lineLimit(lines)
            .minimumScaleFactor(0.78)
            .help(text)
    }

    private var text: String {
        if let draggedLevel { return NotchStatusView.percent(draggedLevel) }
        switch control.note {
        case .authorizing: return language.text("等待輸入管理員密碼⋯")
        case .notAuthorized: return language.text("沒有取得管理員權限")
        case .interrupted: return language.text("已中斷，按「自動」交回")
        case .failed: return language.text("這台 Mac 沒有接受風扇設定")
        case .overheated: return language.text("溫度過高，已交回系統調整")
        case nil: break
        }
        guard case .manual(let level) = control.setting else { return language.text("由系統自動調整") }
        return level == 1 ? language.text("固定在全速") : language.format("固定在 %@", NotchStatusView.percent(level))
    }
}

/// Dragging it holds every fan at that speed. Faint while macOS decides, it then follows the fans.
struct FanBar: View {
    @ObservedObject var control: FanControl
    let fans: [Fan]
    let language: SettingsLanguage
    /// Kept by the view around it, whose caption shows the speed being dragged to.
    let drag: GestureState<Double?>

    /// The speed chosen, or while macOS decides, where the fans are now.
    private var level: Double? {
        if case .manual(let level) = control.setting { return level }
        return fans.isEmpty ? nil : fans.map(\.level).reduce(0, +) / Double(fans.count)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let shown = drag.wrappedValue ?? level ?? 0
            let isHeld = drag.wrappedValue != nil || control.setting != .automatic
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14)).frame(height: 6)
                Capsule().fill(StatusTone.normal.tint.opacity(isHeld ? 1 : 0.45))
                    .frame(width: max(6, width * shown), height: 6)
                Circle().fill(isHeld ? .white : .white.opacity(0.6))
                    .frame(width: 14, height: 14)
                    .offset(x: (width - 14) * shown)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating(drag) { event, level, _ in level = Self.level(at: event.location.x, width: width) }
                    .onEnded { hold(Self.level(at: $0.location.x, width: width)) }
            )
        }
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("風扇轉速"))
        .accessibilityValue(NotchStatusView.percent(level))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.1 : -0.1
            hold(((level ?? 0) * 10).rounded() / 10 + step)
        }
    }

    private func hold(_ level: Double) {
        control.set(.manual(min(1, max(0, level))), language: language)
    }

    /// Whole steps of 5%, so full speed and the slowest are easy to reach.
    static func level(at x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        let level = Double(min(1, max(0, x / width)))
        return (level * 20).rounded() / 20
    }
}

private struct FanAutomaticButton: View {
    @ObservedObject var control: FanControl
    let language: SettingsLanguage

    var body: some View {
        let selected = control.setting == .automatic
        let tint = StatusTone.normal.tint
        Button {
            control.set(.automatic, language: language)
        } label: {
            Text(language.text("自動"))
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 11)
                .frame(height: 26)
                .hoverHighlight(Capsule(), tint: selected ? tint : .white, resting: selected ? 0.24 : 0.08,
                                hover: 0.1, isActive: !selected)
                .foregroundStyle(selected ? tint : .white.opacity(0.85))
                .fixedSize()
        }
        .buttonStyle(.plain)
        .help(language.text("讓系統決定風扇轉速"))
        .accessibilityHint(language.text("讓系統決定風扇轉速"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
