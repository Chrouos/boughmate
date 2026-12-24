import AppKit
import SwiftUI

/// How a sprite moves. Most motions repeat, and all of those follow the same clock, so a blow on
/// one side of the camera lands on the other. One with a start plays once from that moment, so a
/// panel opened halfway through shows it halfway through, and one opened later shows how it ended.
struct SpriteMotion: Equatable {
    struct Track: Equatable {
        let path: String
        /// Moments from 0 to 1 of the motion, and the value at each.
        let times: [Double]
        let values: [Double]
        /// Goes from value to value at one speed instead of easing in and out of each.
        let isSteady: Bool

        init(_ path: String, isSteady: Bool = false, _ points: [(Double, Double)]) {
            self.path = path
            self.isSteady = isSteady
            times = points.map(\.0)
            values = points.map(\.1)
        }

        /// The same, with its moments in seconds.
        init(_ path: String, isSteady: Bool = false, of duration: TimeInterval, _ points: [(Double, Double)]) {
            self.init(path, isSteady: isSteady, points.map { ($0.0 / duration, $0.1) })
        }
    }

    static let round: CFTimeInterval = 1.6
    /// 1 as drawn, -1 looking back. The picture turns inside its layer: a layer that also walks and
    /// shrinks would take a mirror image for half a turn and land on its head.
    static let facing = "facing"

    let tracks: [Track]
    /// The point it turns and stretches around, from the bottom left.
    var anchor = CGPoint(x: 0.5, y: 0)
    /// A motion that repeats takes whole rounds, so it stays on the beat.
    var duration = Self.round
    /// Plays once from here and keeps its last picture. Without one it repeats.
    var start: Date?
    /// How far behind the beat it runs, so a party does not strike as one.
    var delay: CFTimeInterval = 0
    /// Frames each second. Scenery needs fewer than a blow does.
    var pace: Float = 60

    func delayed(by delay: CFTimeInterval) -> Self {
        var motion = self
        motion.delay = delay
        return motion
    }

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

    // MARK: Once

    /// Comes hopping to where it stands and grows on the way. `held` is how far from the middle of the
    /// animal's feet something it carries is held. A shadow comes along without the hops.
    static func arrive(_ walk: QuestWalk, held: CGPoint = .zero, hop: CGFloat = 5) -> Self {
        let scale = walk.from.size / walk.to.size
        let way = CGSize(width: walk.from.point.x - walk.to.point.x - held.x * (1 - scale),
                         height: walk.from.point.y - walk.to.point.y + held.y * (1 - scale))
        return Self(tracks: steps(from: way, to: .zero, during: 0...walk.duration, of: walk.duration, hop: hop)
                        + [Track("transform.scale", isSteady: true, [(0, scale), (1, 1)])], duration: walk.duration, start: walk.start)
    }

    /// Fades in as whoever faces it arrives.
    static func appear(_ walk: QuestWalk) -> Self {
        Self(tracks: [Track("opacity", [(0, 0), (0.55, 0), (1, 1)])], duration: walk.duration, start: walk.start)
    }

    /// Out of sight for as long as someone is on the way.
    static func absent(_ walk: QuestWalk) -> Self {
        Self(tracks: [Track("opacity", [(0, 0), (1, 0)])], duration: walk.duration, start: walk.start)
    }

    /// The last blow, if there was a monster, and two jumps for joy. Then it walks from its `place` home to
    /// the tent, if it has one, and goes in when the bed is no longer its own.
    static func triumph(_ size: CGFloat, jump: CGFloat, from place: QuestSpot? = nil, until: Date = .distantFuture, win: QuestWin) -> Self {
        let leaves = QuestWin.leaves, arrives = QuestWin.arrives
        let goesIn = until == .distantFuture ? nil : until.timeIntervalSince(win.at)
        let all = max(win.duration, (goesIn ?? 0) + 0.25)
        let strikes = win.foe != nil
        var x: [(Double, Double)] = strikes ? [(0, 0), (0.12, -size * 0.05), (0.26, size * 0.18), (0.5, 0)] : [(0, 0)]
        var y: [(Double, Double)] = (strikes ? [(0, 0), (0.12, 0), (0.2, jump * 0.3), (0.3, 0)] : [(0, 0)])
            + [(0.55, 0), (0.72, jump), (0.88, 0), (0.94, 0), (1.1, jump * 0.8), (1.25, 0)]
        var stretch: [(Double, Double)] = [(0, 1), (0.55, 1), (0.6, 0.88), (0.72, 1.06), (0.88, 0.9), (1, 1), (1.25, 1)]
        var width: [(Double, Double)] = [(0, 1)], facing: [(Double, Double)] = [(0, 1)], opacity: [(Double, Double)] = [(0, 1)]
        var ground = 0.0, jumps = 1.4
        if let place {
            let home = way(home: place), scale = QuestSpot.tent.size / place.size
            let path = steps(from: .zero, to: home, during: leaves...arrives, of: all)
            x += zip(path[0].times, path[0].values).map { ($0 * all, $1) }
            y += zip(path[1].times, path[1].values).map { ($0 * all, $1) }
            // It turns its back on the field, and grows as small as whoever sleeps at the tent.
            facing += [(leaves - 0.01, 1), (leaves, -1), (arrives, -1), (arrives + 0.01, 1)]
            width += [(leaves, 1), (arrives, scale)]
            stretch += [(leaves, 1), (arrives, scale)]
            ground = -home.height
            jumps = arrives + 0.1
        }
        if win.session.leveledUp {
            for start in stride(from: jumps, to: min(win.duration, goesIn ?? all) - 0.45, by: 0.45) {
                y += [(start, ground), (start + 0.2, ground + jump * 0.7), (start + 0.4, ground)]
            }
        }
        if let goesIn {
            // Through the opening, which is behind the bed.
            let inside = goesIn + 0.25
            x += [(goesIn, x.last!.1), (inside, x.last!.1 + 5)]
            y += [(goesIn, ground), (inside, ground + 7)]
            width += [(goesIn, width.last!.1), (inside, width.last!.1 * 0.8)]
            stretch += [(goesIn, stretch.last!.1), (inside, stretch.last!.1 * 0.8)]
            opacity += [(goesIn, 1), (inside, 0)]
        }
        func track(_ path: String, isSteady: Bool = false, _ points: [(Double, Double)]) -> Track {
            Track(path, isSteady: isSteady, of: all, points + [(all, points.last!.1)])
        }
        return Self(tracks: [track("transform.translation.x", x), track("transform.translation.y", y), track("transform.scale.x", width),
                             track("transform.scale.y", stretch), track(Self.facing, isSteady: true, facing), track("opacity", opacity)],
                    duration: all, start: win.at)
    }

    /// An animal's shadow stays under it all the way home, where it lies down.
    static func shadow(from place: QuestSpot, win: QuestWin) -> Self {
        let all = win.duration, leaves = QuestWin.leaves, arrives = QuestWin.arrives, scale = QuestSpot.tent.size / place.size
        return Self(tracks: steps(from: .zero, to: way(home: place), during: leaves...arrives, of: all, hop: 0) + [
            Track("transform.scale", isSteady: true, of: all, [(0, 1), (leaves, 1), (arrives, scale), (all, scale)]),
            Track("opacity", of: all, [(0, 1), (arrives - 0.2, 1), (arrives, 0), (all, 0)])
        ], duration: all, start: win.at)
    }

    /// A monster's goes with it.
    static func shadowFades(win: QuestWin) -> Self {
        Self(tracks: [Track("opacity", of: win.duration, [(0, 1), (0.6, 1), (0.72, 0), (win.duration, 0)])], duration: win.duration, start: win.at)
    }

    /// Does nothing by itself.
    static let still = Self(tracks: [])

    /// The weapon's last swing. It is put away before the walk home.
    static func lastSwing(_ size: CGFloat, jump: CGFloat, win: QuestWin) -> Self {
        let all = win.duration
        return Self(tracks: [
            Track("transform.translation.x", of: all, [(0, 0), (0.12, -size * 0.06), (0.26, size * 0.18), (0.5, 0), (all, 0)]),
            Track("transform.translation.y", of: all, [(0, 0), (0.55, 0), (0.72, jump), (0.88, 0), (all, 0)]),
            Track("transform.rotation.z", of: all, [(0, 0), (0.12, 0.5), (0.26, -1), (0.5, 0.06), (0.72, 0.3), (0.88, 0), (all, 0)]),
            Track("opacity", of: all, [(0, 1), (0.95, 1), (1.15, 0), (all, 0)])
        ], anchor: CGPoint(x: 0.1, y: 0.1), duration: all, start: win.at)
    }

    /// Knocked back by the last blow, it tumbles and is gone behind the puff.
    static func fall(back: CGFloat, up: CGFloat, win: QuestWin) -> Self {
        let all = win.duration
        return Self(tracks: [
            Track("transform.translation.x", of: all, [(0, 0), (0.24, 0), (0.62, back), (all, back)]),
            Track("transform.translation.y", of: all, [(0, 0), (0.24, 0), (0.4, up), (0.62, up * 0.6), (all, up * 0.6)]),
            Track("transform.rotation.z", of: all, [(0, 0), (0.24, 0), (0.62, -0.75), (all, -0.75)]),
            Track("transform.scale", of: all, [(0, 1), (0.24, 1), (0.28, 0.9), (0.4, 0.95), (0.62, 0.75), (0.75, 0.3), (all, 0.3)]),
            Track("opacity", of: all, [(0, 1), (0.6, 1), (0.72, 0), (all, 0)])
        ], duration: all, start: win.at)
    }

    /// The cloud a beaten monster leaves.
    static func puff(_ size: CGFloat, win: QuestWin) -> Self {
        Self(tracks: [
            Track("opacity", of: win.duration, [(0, 0), (0.52, 0), (0.6, 1), (0.9, 0.9), (1.15, 0), (win.duration, 0)]),
            Track("transform.scale", of: win.duration, [(0, 0.3), (0.52, 0.3), (0.72, 1), (1.15, 1.25), (win.duration, 1.25)]),
            Track("transform.translation.y", of: win.duration, [(0, 0), (0.6, 0), (1.15, size * 0.16), (win.duration, size * 0.16)])
        ], anchor: CGPoint(x: 0.5, y: 0.3), duration: win.duration, start: win.at)
    }

    /// Springs up at `moment` seconds into the win, once the monster is out of the way.
    static func pop(after moment: TimeInterval, win: QuestWin) -> Self {
        Self(tracks: [
            Track("opacity", of: win.duration, [(0, 0), (moment, 0), (moment + 0.1, 1), (win.duration, 1)]),
            Track("transform.scale", of: win.duration, [(0, 0.2), (moment, 0.2), (moment + 0.2, 1.3), (moment + 0.34, 0.92), (moment + 0.46, 1),
                                                         (win.duration, 1)])
        ], anchor: CGPoint(x: 0.5, y: 0.5), duration: win.duration, start: win.at)
    }

    private static func way(home place: QuestSpot) -> CGSize {
        CGSize(width: QuestSpot.tent.point.x - place.point.x, height: QuestSpot.tent.point.y - place.point.y)
    }

    /// Two tracks that go in short hops at one speed. The page counts down its height, a layer counts up.
    private static func steps(from: CGSize, to: CGSize, during span: ClosedRange<TimeInterval>, of duration: TimeInterval,
                              hop: CGFloat = 5) -> [Track] {
        let length = span.upperBound - span.lowerBound, hops = max(1, Int((length / 0.22).rounded()))
        let steps = (0...hops * 2).map { step -> (time: Double, share: Double, lift: Double) in
            let share = Double(step) / Double(hops * 2)
            return (span.lowerBound + share * length, share, step % 2 == 1 ? hop : 0)
        }
        return [
            Track("transform.translation.x", isSteady: true, of: duration, steps.map { ($0.time, from.width + (to.width - from.width) * $0.share) }),
            Track("transform.translation.y", of: duration, steps.map { ($0.time, -(from.height + (to.height - from.height) * $0.share) + $0.lift) })
        ]
    }

    // MARK: Joy and scenery

    /// Breathes, for whoever stands and thinks.
    static let breathing = Self(tracks: [Track("transform.scale.y", [(0, 1), (0.5, 0.95), (1, 1)])], duration: 2 * round, pace: 20)

    /// Floats a little up and down.
    static let bob = Self(tracks: [Track("transform.translation.y", [(0, 0), (0.5, 3), (1, 0)])], duration: round, pace: 30)

    /// Dims and lights up again.
    static let twinkle = Self(tracks: [
        Track("opacity", [(0, 1), (0.45, 1), (0.6, 0.15), (0.75, 1), (1, 1)])
    ], anchor: CGPoint(x: 0.5, y: 0.5), duration: 3 * round, pace: 20)

    /// Flashes for a moment, then waits.
    static let glint = Self(tracks: [
        Track("opacity", [(0, 0), (0.06, 1), (0.16, 1), (0.24, 0), (1, 0)]),
        Track("transform.scale", [(0, 0.2), (0.12, 1.2), (0.24, 0.2), (1, 0.2)]),
        Track("transform.rotation.z", [(0, 0), (0.24, 0.8), (1, 0.8)])
    ], anchor: CGPoint(x: 0.5, y: 0.5), duration: 2 * round, pace: 30)

    /// Hangs from its top and swings.
    static let sway = Self(tracks: [Track("transform.rotation.z", [(0, 0.3), (0.5, -0.3), (1, 0.3)])],
                           anchor: CGPoint(x: 0.5, y: 1), duration: 2 * round, pace: 30)

    /// Takes off, climbs away and is gone; then the next one goes.
    static let fly = Self(tracks: [
        Track("opacity", [(0, 0), (0.08, 1), (0.6, 1), (0.8, 0), (1, 0)]),
        Track("transform.translation.x", [(0, -8), (0.1, -6), (0.8, 34), (1, 34)]),
        Track("transform.translation.y", [(0, -5), (0.1, -4), (0.8, 16), (1, 16)])
    ], duration: round)

    /// Crosses the sky once in a while.
    static func shoot(_ distance: CGFloat) -> Self {
        Self(tracks: [
            Track("opacity", [(0, 0), (0.012, 1), (0.05, 1), (0.075, 0), (1, 0)]),
            Track("transform.translation.x", isSteady: true, [(0, distance * 0.5), (0.075, -distance * 0.5), (1, -distance * 0.5)]),
            Track("transform.translation.y", isSteady: true, [(0, distance * 0.125), (0.075, -distance * 0.125), (1, -distance * 0.125)])
        ], duration: 8 * round, pace: 30)
    }
}

/// Draws its content once and lets Core Animation move the picture. The render server does the
/// moving, so it is smooth at the display's pace and costs the app nothing between rounds.
/// At rest it is the content itself.
struct MovingSprite<Content: View>: View {
    /// Changes whenever the content would look different, so the picture is drawn again.
    let key: AnyHashable
    let motion: SpriteMotion
    /// Plays once first; the motion joins in on the next beat after it.
    var entrance: SpriteMotion?
    let moves: Bool
    /// Seen only while it moves, like sparks.
    var isEffect = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        // The still content gives the size and takes over when motion stops.
        content().opacity(moves || isEffect ? 0 : 1).overlay {
            if moves { MovingLayer(key: key, motion: motion, entrance: entrance, isEffect: isEffect, content: content) }
        }
    }
}

private struct MovingLayer<Content: View>: NSViewRepresentable {
    let key: AnyHashable
    let motion: SpriteMotion
    let entrance: SpriteMotion?
    let isEffect: Bool
    let content: () -> Content

    func makeNSView(context: Context) -> MovingLayerView { MovingLayerView() }

    func updateNSView(_ view: MovingLayerView, context: Context) {
        let content = content
        view.update(key: key, motion: motion, entrance: entrance, isEffect: isEffect) { size, scale in
            let renderer = ImageRenderer(content: content().frame(width: size.width, height: size.height))
            renderer.scale = scale
            return renderer.cgImage
        }
    }
}

final class MovingLayerView: NSView {
    /// Moves the picture inside it, which only ever turns to look back.
    private let sprite = CALayer()
    private let picture = CALayer()
    private var key: AnyHashable?
    private var drawn: (size: CGSize, scale: CGFloat)?
    private var motion: SpriteMotion?
    private var entrance: SpriteMotion?
    private var render: ((CGSize, CGFloat) -> CGImage?)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = false
        layer?.addSublayer(sprite)
        sprite.addSublayer(picture)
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

    func update(key: AnyHashable, motion: SpriteMotion, entrance: SpriteMotion?, isEffect: Bool, render: @escaping (CGSize, CGFloat) -> CGImage?) {
        self.render = render
        // What shows before a motion begins and between two of them. Sparks belong to a blow, so they wait unseen.
        withoutActions { sprite.opacity = isEffect ? 0 : 1 }
        if key != self.key {
            self.key = key
            drawn = nil
        }
        redrawIfNeeded()
        if motion != self.motion || entrance != self.entrance {
            self.motion = motion
            self.entrance = entrance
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
            picture.frame = sprite.bounds
        }
    }

    private func redrawIfNeeded() {
        guard bounds.width > 0, bounds.height > 0, let render else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if let drawn, drawn.size == bounds.size, drawn.scale == scale { return }
        drawn = (bounds.size, scale)
        withoutActions {
            picture.contentsScale = scale
            picture.contents = render(bounds.size, scale)
        }
    }

    private func animate() {
        sprite.removeAllAnimations()
        picture.removeAllAnimations()
        guard window != nil, let motion else { return }
        let now = CACurrentMediaTime()
        func moment(_ date: Date) -> CFTimeInterval { now + date.timeIntervalSinceNow }
        var joins = now
        if let entrance, let start = entrance.start, moment(start) + entrance.duration > now {
            joins = moment(start) + entrance.duration
            add(entrance, from: moment(start), as: "entrance")
        }
        if let start = motion.start {
            add(motion, from: moment(start), as: "motion")
        } else {
            // All rounds begin on the same beat, whenever a sprite joins.
            let beat = ((joins - motion.delay) / motion.duration).rounded(joins > now ? .up : .down) * motion.duration
            add(motion, from: beat + motion.delay, as: "motion")
        }
    }

    private func add(_ motion: SpriteMotion, from begin: CFTimeInterval, as name: String) {
        for track in motion.tracks {
            let turns = track.path == SpriteMotion.facing, layer = turns ? picture : sprite
            let move = CAKeyframeAnimation(keyPath: turns ? "transform.scale.x" : track.path)
            move.values = track.values
            move.keyTimes = track.times.map { NSNumber(value: $0) }
            move.timingFunctions = Array(repeating: CAMediaTimingFunction(name: track.isSteady ? .linear : .easeInEaseOut),
                                         count: max(0, track.values.count - 1))
            move.duration = motion.duration
            move.beginTime = layer.convertTime(begin, from: nil)
            move.repeatCount = motion.start == nil ? .infinity : 1
            // An entrance hands over to the motion after it; a motion that plays once has nothing after it.
            move.fillMode = motion.start != nil && name == "motion" ? .both : .removed
            move.isRemovedOnCompletion = false
            move.preferredFrameRateRange = CAFrameRateRange(minimum: motion.pace / 2, maximum: motion.pace, preferred: motion.pace)
            layer.add(move, forKey: name + "." + track.path)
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
