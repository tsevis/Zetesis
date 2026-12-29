import AppKit
import SwiftUI

/// Gives the window's toolbar the colour of the room's trim. SwiftUI's own background for the toolbar
/// is laid over the system's grey one; a clear title bar over a window of that colour has no grey in it.
struct WindowTint: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { TintView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class TintView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.titlebarAppearsTransparent = true
            window?.backgroundColor = .roomTrim
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension NSColor {
    /// `RoomTrim` for AppKit: it changes with the appearance of the window that shows it.
    static let roomTrim = NSColor(name: "RoomTrim") { appearance in
        var environment = EnvironmentValues()
        environment.colorScheme = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
        let trim = RoomTrim().resolve(in: environment)
        return NSColor(srgbRed: CGFloat(trim.red), green: CGFloat(trim.green), blue: CGFloat(trim.blue), alpha: 1)
    }
}
