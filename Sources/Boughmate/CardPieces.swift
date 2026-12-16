import SwiftUI

/// A Home card's glyph on its tinted tile.
struct CardIcon: View {
    let name: String
    let tint: Color
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 27, height: 27)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}

/// The bar on a Home card. It keeps a round end even when nearly empty.
struct CardMeter: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(tint.gradient)
                    .frame(width: max(6, geometry.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A one-column Home card: the glyph over a short reading, centred. The reading shrinks beside the
/// edit buttons; the icon alone shows when even that is too narrow.
struct NarrowCard<Content: View, Icon: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content
    @ViewBuilder let icon: Icon

    var body: some View {
        Group {
            if width >= 26 {
                VStack(spacing: 4) { content }
            } else {
                icon
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The main action on the Timer and Keep Awake pages.
struct TintedCapsuleButton: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .hoverHighlight(Capsule(), tint: tint, resting: 0.2, hover: 0.12)
                .overlay { Capsule().strokeBorder(tint.opacity(0.35)) }
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }
}

/// How far a one-column card's text may shrink to fit beside the edit buttons.
let narrowCardScale: CGFloat = 0.6

extension View {
    /// The small line above a Home card's reading.
    func cardTitle(_ tone: StatusTone = .normal) -> some View {
        font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(tone.isAlert ? tone.tint : .white.opacity(0.72))
    }

    func narrowReading() -> some View {
        font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(narrowCardScale)
    }

    /// Sets a face inside a black rim, so the circles left of the bar read as one row against any
    /// wallpaper.
    func compactCircle(_ diameter: CGFloat) -> some View {
        clipShape(Circle())
            .padding(min(6, max(2, diameter * 0.1)))
            .frame(width: diameter, height: diameter)
            .background(.black, in: Circle())
    }
}
