import AppKit
import SwiftUI

/// How a sprite moves during one round of a fight. Every sprite follows the same clock, so a blow
/// on one side of the camera lands on the other.
struct SpriteMotion: Equatable {
    struct Track: Equatable {
        let path: String
        /// Moments of the round from 0 to 1, and the value at each.
        let times: [Double]
        let values: [Double]

        init(_ path: String, _ points: [(Double, Double)]) {
            self.path = path
            times = points.map(\.0)
            values = points.map(\.1)
        }
    }

    static let round: CFTimeInterval = 1.6

    let tracks: [Track]
    /// The point it turns and stretches around, from the bottom left.
    var anchor = CGPoint(x: 0.5, y: 0)

    /// Leans back, jumps at the monster and settles.
    static func lunge(_ size: CGFloat) -> Self {
        Self(tracks: [
            Track("transform.translation.x", [(0, 0), (0.16, -size * 0.05), (0.3, size * 0.15), (0.38, size * 0.13), (0.58, 0), (1, 0)]),
            Track("transform.translation.y", [(0, 0), (0.16, 0), (0.25, size * 0.1), (0.34, 0), (1, 0)]),
            Track("transform.scale.y", [(0, 1), (0.16, 0.9), (0.26, 1.06), (0.36, 0.95), (0.5, 1), (0.75, 0.97), (1, 1)])
        ])
    }

    /// Raises the weapon and brings it down, held at the grip.
    static func swing(_ size: CGFloat) -> Self {
        Self(tracks: [
            Track("transform.translation.x", [(0, 0), (0.16, -size * 0.06), (0.3, size * 0.16), (0.38, size * 0.14), (0.58, 0), (1, 0)]),
            Track("transform.translation.y", [(0, 0), (0.25, size * 0.1), (0.34, 0), (1, 0)]),
            Track("transform.rotation.z", [(0, 0), (0.18, 0.5), (0.32, -1), (0.4, -0.95), (0.62, 0.06), (0.72, 0), (1, 0)])
        ], anchor: CGPoint(x: 0.1, y: 0.1))
    }

    /// The cut that leaves the weapon for the other side.
    static func slash(_ size: CGFloat) -> Self {
        Self(tracks: [
            Track("opacity", [(0, 0), (0.27, 0), (0.31, 1), (0.36, 0.9), (0.43, 0), (1, 0)]),
            Track("transform.translation.x", [(0, 0), (0.27, 0), (0.43, size * 0.5), (0.44, 0), (1, 0)])
        ])
    }

    /// Pushed back by the blow; whatever flies keeps bobbing.
    static func recoil(_ size: CGFloat, flies: Bool) -> Self {
        let lift = size * 0.07
        return Self(tracks: [
            Track("transform.translation.x", [(0, 0), (0.4, 0), (0.46, size * 0.12), (0.56, size * 0.04), (0.66, -size * 0.02), (0.76, 0), (1, 0)]),
            Track("transform.scale.x", [(0, 1), (0.4, 1), (0.45, 0.86), (0.55, 1.06), (0.66, 1), (1, 1)]),
            flies ? Track("transform.translation.y", [(0, 0), (0.25, lift), (0.5, 0), (0.75, lift), (1, 0)])
                  : Track("transform.scale.y", [(0, 1), (0.2, 0.95), (0.4, 1), (0.45, 1.08), (0.56, 0.95), (0.68, 1), (0.84, 0.95), (1, 1)])
        ])
    }

    /// Sparks where the blow lands.
    static let burst = Self(tracks: [
        Track("opacity", [(0, 0), (0.4, 0), (0.43, 1), (0.5, 0.9), (0.6, 0), (1, 0)]),
        Track("transform.scale", [(0, 0.3), (0.4, 0.3), (0.6, 1.3), (0.61, 0.3), (1, 0.3)])
    ], anchor: CGPoint(x: 0.5, y: 0.5))

    /// A boss breathes at those before it.
    static let breath = Self(tracks: [
        Track("opacity", [(0, 0), (0.28, 0), (0.34, 1), (0.52, 0.95), (0.62, 0), (1, 0)]),
        Track("transform.scale.x", [(0, 0.3), (0.28, 0.3), (0.45, 1), (0.62, 1.15), (0.63, 0.3), (1, 0.3)])
    ], anchor: CGPoint(x: 1, y: 0.5))

    /// Jumps for joy over a new level.
    static func cheer(_ size: CGFloat) -> Self {
        Self(tracks: [
            Track("transform.translation.y", [(0, 0), (0.08, 0), (0.24, size * 0.16), (0.4, 0), (0.5, 0), (0.64, size * 0.1), (0.78, 0), (1, 0)]),
            Track("transform.scale.y", [(0, 1), (0.08, 0.88), (0.2, 1.05), (0.42, 0.9), (0.5, 0.95), (0.64, 1.03), (0.8, 0.94), (0.9, 1), (1, 1)])
        ])
    }
}

/// Draws its content once and lets Core Animation move the picture. The render server does the
/// moving, so it is smooth at the display's pace and costs the app nothing between rounds.
/// At rest it is the content itself.
struct MovingSprite<Content: View>: View {
    /// Changes whenever the content would look different, so the picture is drawn again.
    let key: AnyHashable
    let motion: SpriteMotion
    let moves: Bool
    /// Seen only while it moves, like sparks.
    var isEffect = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        // The still content gives the size and takes over when motion stops.
        content().opacity(moves || isEffect ? 0 : 1).overlay {
            if moves { MovingLayer(key: key, motion: motion, content: content) }
        }
    }
}

private struct MovingLayer<Content: View>: NSViewRepresentable {
    let key: AnyHashable
    let motion: SpriteMotion
    let content: () -> Content

    func makeNSView(context: Context) -> MovingLayerView { MovingLayerView() }

    func updateNSView(_ view: MovingLayerView, context: Context) {
        let content = content
        view.update(key: key, motion: motion) { size, scale in
            let renderer = ImageRenderer(content: content().frame(width: size.width, height: size.height))
            renderer.scale = scale
            return renderer.cgImage
        }
    }
}

final class MovingLayerView: NSView {
    private let sprite = CALayer()
    private var key: AnyHashable?
    private var drawn: (size: CGSize, scale: CGFloat)?
    private var motion: SpriteMotion?
    private var render: ((CGSize, CGFloat) -> CGImage?)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = false
        layer?.addSublayer(sprite)
    }

    required init?(coder: NSCoder) { nil }

    // A picture inside a button; clicks belong to the button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        place()
        redrawIfNeeded()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        redrawIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        redrawIfNeeded()
        animate()
    }

    func update(key: AnyHashable, motion: SpriteMotion, render: @escaping (CGSize, CGFloat) -> CGImage?) {
        self.render = render
        if key != self.key {
            self.key = key
            drawn = nil
        }
        redrawIfNeeded()
        if motion != self.motion {
            self.motion = motion
            place()
            animate()
        }
    }

    private func place() {
        let anchor = motion?.anchor ?? CGPoint(x: 0.5, y: 0)
        withoutActions {
            sprite.anchorPoint = anchor
            sprite.bounds = CGRect(origin: .zero, size: bounds.size)
            sprite.position = CGPoint(x: bounds.width * anchor.x, y: bounds.height * anchor.y)
        }
    }

    private func redrawIfNeeded() {
        guard bounds.width > 0, bounds.height > 0, let render else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if let drawn, drawn.size == bounds.size, drawn.scale == scale { return }
        drawn = (bounds.size, scale)
        withoutActions {
            sprite.contentsScale = scale
            sprite.contents = render(bounds.size, scale)
        }
    }

    private func animate() {
        sprite.removeAllAnimations()
        guard window != nil, let motion else { return }
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        // All rounds begin on the same beat, whenever a sprite joins.
        let beat = (CACurrentMediaTime() / SpriteMotion.round).rounded(.down) * SpriteMotion.round
        for track in motion.tracks {
            let move = CAKeyframeAnimation(keyPath: track.path)
            move.values = track.values
            move.keyTimes = track.times.map { NSNumber(value: $0) }
            move.timingFunctions = Array(repeating: ease, count: max(0, track.values.count - 1))
            move.duration = SpriteMotion.round
            move.beginTime = sprite.convertTime(beat, from: nil)
            move.repeatCount = .infinity
            move.isRemovedOnCompletion = false
            move.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            sprite.add(move, forKey: track.path)
        }
    }

    private func withoutActions(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// Pixel art as a view of its own size.
struct PixelSprite: View {
    let art: PixelArt
    let unit: CGFloat

    var body: some View {
        Canvas { drawing, size in art.draw(in: drawing, x: size.width / 2, y: size.height, unit: unit) }
            .frame(width: CGFloat(art.width) * unit, height: CGFloat(art.rows.count) * unit)
    }
}
