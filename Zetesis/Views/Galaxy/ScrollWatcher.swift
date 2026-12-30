import AppKit
import SwiftUI

/// Hears the scroll wheel, the pinch and the turn of two fingers over the view it lies behind, which SwiftUI does not pass on.
struct ScrollWatcher: NSViewRepresentable {
    enum Move {
        /// Two fingers sliding: the sky follows them.
        case slide(CGSize)
        /// A wheel or a pinch at a point of the view: nearer by this factor.
        case zoom(CGFloat, at: CGPoint)
        /// Two fingers turning: the sky turns with them, by this angle.
        case turn(CGFloat)
    }

    /// Off while the pointer is on something over the view that scrolls by itself.
    var isOn = true
    let onMove: (Move) -> Void

    func makeNSView(context: Context) -> Watcher { Watcher() }

    func updateNSView(_ view: Watcher, context: Context) { (view.isOn, view.onMove) = (isOn, onMove) }

    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        var isOn = true
        var onMove: ((Move) -> Void)?
        private var monitor: Any?
        private static let wheelStep = 0.12

        override var isFlipped: Bool { true }

        // Clicks and drags go to the sky itself.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify, .rotate]) { [weak self] event in
                self?.heard(event) == true ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        /// True when the event was over this view and is used up.
        private func heard(_ event: NSEvent) -> Bool {
            guard isOn, event.window === window, window != nil else { return false }
            let point = convert(event.locationInWindow, from: nil)
            guard bounds.contains(point) else { return false }
            if event.type == .magnify {
                onMove?(.zoom(1 + event.magnification, at: point))
            } else if event.type == .rotate {
                // The event turns against the clock in degrees; the view's angles run with it.
                onMove?(.turn(-CGFloat(event.rotation) * .pi / 180))
            } else if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.command) {
                onMove?(.slide(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY)))
            } else {
                let turns = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 40 : event.scrollingDeltaY
                onMove?(.zoom(exp(turns * Self.wheelStep), at: point))
            }
            return true
        }
    }
}
