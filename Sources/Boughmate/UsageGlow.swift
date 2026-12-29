import SwiftUI

/// What the glow around the collapsed bar shows. Apart from the controller, so its frequent updates
/// never redraw the glow: it stands still until a reading changes or an agent asks.
@MainActor
final class UsageGlowModel: ObservableObject {
    @Published private(set) var services: [[AIUsageWindow]] = []
    /// Counts the requests, each of which brightens the glow for a moment.
    @Published private(set) var requests = 0

    /// Takes one list of windows per service, in the order they run from left to right.
    func show(_ readings: [[AIUsageWindow]]) {
        if services != readings { services = readings }
    }

    func noteRequest() { requests += 1 }

    /// One tone per service that has a live reading, from its most used window.
    nonisolated static func tones(_ services: [[AIUsageWindow]], now: Date) -> [StatusTone] {
        services.compactMap { windows in
            windows.filter { !$0.isExpired(at: now) }.map(\.usedPercent).max().map { StatusTone.codex($0) }
        }
    }

    /// When a window resets, so its reading leaves on time.
    var resetDates: [Date] {
        services.joined().compactMap { $0.resetsAt.map(Date.init(timeIntervalSince1970:)) }.filter { $0 > .now }
    }
}

/// A soft rim outside the collapsed bar, coloured by how much of each service's quota is used.
struct UsageGlowView: View {
    /// The room around the bar that the glow fades out in.
    static let margin: CGFloat = 18
    static let cornerRadius: CGFloat = 18
    private static let restingOpacity = 0.7

    @ObservedObject var model: UsageGlowModel
    var allowsMotion = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.moments(model.resetDates)) { context in
            let tones = UsageGlowModel.tones(model.services, now: max(context.date, .now))
            if !tones.isEmpty {
                rim(tones)
                    .phaseAnimator([false, true, false, true],
                                   trigger: allowsMotion && !reduceMotion ? model.requests : 0) { glow, isBright in
                        glow.opacity(isBright ? 1 : Self.restingOpacity)
                    } animation: { _ in .easeInOut(duration: 0.4) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rim(_ tones: [StatusTone]) -> some View {
        let outline = UnevenRoundedRectangle(bottomLeadingRadius: Self.cornerRadius, bottomTrailingRadius: Self.cornerRadius)
        let colors = LinearGradient(stops: Self.stops(tones), startPoint: .leading, endPoint: .trailing)
        return ZStack {
            outline.stroke(colors, lineWidth: 12).blur(radius: 6)
            outline.stroke(colors, lineWidth: 4).blur(radius: 1)
            // Nothing is left under the bar itself, or it would show through the see-through themes.
            outline.fill(.black).blendMode(.destinationOut)
        }
        .padding([.horizontal, .bottom], Self.margin)
        .compositingGroup()
    }

    /// Each service keeps a stretch of its own colour, with a short blend between neighbours.
    static func stops(_ tones: [StatusTone]) -> [Gradient.Stop] {
        let share = 1 / CGFloat(max(1, tones.count)), blend = share * 0.15
        return tones.enumerated().flatMap { index, tone in
            let start = CGFloat(index) * share
            return [Gradient.Stop(color: tone.tint, location: index == 0 ? 0 : start + blend),
                    Gradient.Stop(color: tone.tint, location: index == tones.count - 1 ? 1 : start + share - blend)]
        }
    }
}
