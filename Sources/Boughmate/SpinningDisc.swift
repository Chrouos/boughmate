import AppKit
import SwiftUI

/// Turns a still picture of its content on a Core Animation layer. The render server does the
/// turning, so a playing record costs the app nothing between frames; a timeline that redraws
/// the view each frame kept the whole collapsed panel re-evaluating at 15–30 times a second.
struct SpinningDisc<Content: View>: NSViewRepresentable {
    /// Changes whenever the content would look different, so the picture is drawn again.
    let key: AnyHashable
    let spins: Bool
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> SpinningLayerView { SpinningLayerView() }

    func updateNSView(_ view: SpinningLayerView, context: Context) {
        let content = content
        view.update(key: key, spins: spins) { size, scale in
            let renderer = ImageRenderer(content: content().frame(width: size.width, height: size.height))
            renderer.scale = scale
            return renderer.cgImage
        }
    }
}

final class SpinningLayerView: NSView {
    /// Seconds for one turn, the pace the timeline-driven record used.
    static let secondsPerTurn: CFTimeInterval = 9

    private let disc = CALayer()
    private var key: AnyHashable?
    private var drawn: (size: CGSize, scale: CGFloat)?
    private var spins = false
    private var render: ((CGSize, CGFloat) -> CGImage?)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        disc.contentsGravity = .resizeAspect
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { nil }

    // The record is a picture inside a SwiftUI button; clicks belong to the button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.bounds = bounds
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        redrawIfNeeded()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        redrawIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        redrawIfNeeded()
        applySpin()
    }

    func update(key: AnyHashable, spins: Bool, render: @escaping (CGSize, CGFloat) -> CGImage?) {
        self.render = render
        if key != self.key {
            self.key = key
            drawn = nil
        }
        redrawIfNeeded()
        if spins != self.spins {
            self.spins = spins
            applySpin()
        }
    }

    private func redrawIfNeeded() {
        guard bounds.width > 0, bounds.height > 0, let render else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if let drawn, drawn.size == bounds.size, drawn.scale == scale { return }
        drawn = (bounds.size, scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.contentsScale = scale
        disc.contents = render(bounds.size, scale)
        CATransaction.commit()
    }

    /// Starts the turn from upright, or stops it and stands the record upright again, as before.
    private func applySpin() {
        disc.removeAnimation(forKey: "spin")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.transform = CATransform3DIdentity
        CATransaction.commit()
        guard spins, window != nil else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi   // clockwise on a layer whose y axis points up
        spin.duration = Self.secondsPerTurn
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        // A small record reads as smooth at 15 frames a second; nothing needs the display's full rate.
        spin.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 15)
        disc.add(spin, forKey: "spin")
    }
}
