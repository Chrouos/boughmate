import AppKit
import SwiftUI

/// Lets a mouse wheel, which only turns up and down, scroll the gallery of widgets sideways.
struct HomeGalleryWheelScroll: NSViewRepresentable {
    func makeNSView(context: Context) -> WheelView { WheelView() }
    func updateNSView(_ view: WheelView, context: Context) {}
    static func dismantleNSView(_ view: WheelView, coordinator: ()) { view.removeMonitor() }

    final class WheelView: NSView {
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.scrollGallery(with: event) == true ? nil : event
            }
        }

        func removeMonitor() {
            guard let monitor else { return }
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }

        private func scrollGallery(with event: NSEvent) -> Bool {
            guard !event.hasPreciseScrollingDeltas, event.scrollingDeltaX == 0,
                  event.scrollingDeltaY != 0, let window,
                  let scrollView = enclosingScrollView else { return false }
            let clipView = scrollView.contentView
            let windowLocation: NSPoint
            if let eventWindow = event.window {
                guard eventWindow === window else { return false }
                windowLocation = event.locationInWindow
            } else {
                let screenLocation = event.locationInWindow
                guard NSWindow.windowNumber(at: screenLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
                else { return false }
                windowLocation = window.convertPoint(fromScreen: screenLocation)
            }
            let location = clipView.convert(windowLocation, from: nil)
            guard clipView.bounds.contains(location) else { return false }

            var bounds = clipView.bounds
            bounds.origin.x -= event.scrollingDeltaY * scrollView.horizontalLineScroll
            let origin = clipView.constrainBoundsRect(bounds).origin
            guard origin.x != clipView.bounds.origin.x else { return false }
            clipView.scroll(to: origin)
            scrollView.reflectScrolledClipView(clipView)
            return true
        }
    }
}
