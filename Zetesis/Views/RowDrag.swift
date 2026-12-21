import AppKit
import SwiftUI

/// Drags across a row of a List. The table under a List takes a drag away from a SwiftUI gesture after its
/// first step, so this view, laid over the row, keeps the press for itself; one that was only a click it sends
/// again, to what lies under it.
struct RowDrag: NSViewRepresentable {
    /// Where the press was, in the window, and how far the pointer has gone sideways since.
    let onChanged: (CGPoint, Double) -> Void
    let onEnded: () -> Void

    func makeNSView(context: Context) -> Surface { Surface() }

    func updateNSView(_ view: Surface, context: Context) {
        (view.onChanged, view.onEnded) = (onChanged, onEnded)
    }

    final class Surface: NSView {
        var onChanged: ((CGPoint, Double) -> Void)?
        var onEnded: (() -> Void)?
        private var press: NSEvent?
        private var isDragging = false
        private var isLettingThrough = false

        /// Only the left button is of interest: menus, scrolling and pointing are the row's own, and with ⌥
        /// held the book is carried to a topic.
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard !isLettingThrough, let event = NSApp.currentEvent, event.type == .leftMouseDown,
                  !event.modifierFlags.contains(.option) else { return nil }
            return super.hitTest(point)
        }

        /// As on the shelves, a drag in a window that is not in front counts.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) { (press, isDragging) = (event, false) }

        override func mouseDragged(with event: NSEvent) {
            guard let start = press?.locationInWindow else { return }
            let at = event.locationInWindow
            isDragging = isDragging || hypot(at.x - start.x, at.y - start.y) >= LeafDesk.slack
            if isDragging { onChanged?(start, at.x - start.x) }
        }

        override func mouseUp(with event: NSEvent) {
            guard let press else { return }
            self.press = nil
            if isDragging {
                isDragging = false
                onEnded?()
            } else {
                // The table follows a press until the button is up: that must already be waiting for it.
                NSApp.postEvent(event, atStart: true)
                isLettingThrough = true
                window?.sendEvent(press)
                isLettingThrough = false
            }
        }
    }
}
