import AppKit
import SwiftUI

/// The field on the room's slip where a page is typed. It takes the keys as soon as it is on the slip:
/// Return goes to the page, Esc or a click elsewhere leaves the reader where they were.
struct PageField: NSViewRepresentable {
    /// Goes to the page that was typed and says whether there was one.
    let go: (String) -> Bool
    /// Typing is over, with or without a page.
    let end: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> KeyTakingField {
        let field = KeyTakingField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.font = .monospacedDigitSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .regular)
        field.placeholderString = String(localized: "Page")
        field.setAccessibilityLabel(String(localized: "Go to Page…"))
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.submit(_:))
        // Only Return goes to a page: a click elsewhere must not.
        (field.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false
        return field
    }

    func updateNSView(_ field: KeyTakingField, context: Context) {
        context.coordinator.go = go
        context.coordinator.end = end
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var go: ((String) -> Bool)?
        var end: (() -> Void)?

        @objc func submit(_ field: NSTextField) {
            // What is no page stays in the field, to be typed again.
            if go?(field.stringValue) == true { end?() } else { NSSound.beep() }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            guard command == #selector(NSResponder.cancelOperation(_:)) else { return false }
            end?()
            return true
        }

        func controlTextDidEndEditing(_ note: Notification) {
            // Return ends the editing too, and has its own answer in `submit`.
            let movement = note.userInfo?["NSTextMovement"] as? Int
            guard movement != NSTextMovement.return.rawValue else { return }
            end?()
        }
    }
}

final class KeyTakingField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        // On the next turn of the run loop, when the slip has finished changing round the field.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            window.makeFirstResponder(self)
        }
    }
}
