import SwiftUI

/// The switch for updates while the app is closed, and what to do when macOS does not allow them.
struct BackgroundSettings: View {
    @Environment(LibraryModel.self) private var model
    @State private var isOn = false
    @State private var state = BackgroundAgent.State.off
    @State private var isBusy = false
    @State private var failure: String?

    var body: some View {
        SettingsSwitch(icon: "moon.fill", title: "Also update while Zetesis is closed",
                       text: "macOS starts the update by itself when a book is added.", isOn: $isOn)
            .disabled(isBusy)
            .onChange(of: isOn) { _, on in set(on) }
            .onAppear(perform: look)
            // The person may come back from System Settings.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in look() }
        if state == .notAllowed {
            SettingsAction(icon: "hand.raised.fill", title: "macOS does not allow it yet",
                           text: "Switch Zetesis on in System Settings, under Login Items & Extensions.",
                           button: "Open System Settings") { BackgroundAgent.openSystemSettings() }
        }
        if let failure { Text(failure).foregroundStyle(.red) }
    }

    private func look() {
        guard !isBusy else { return }
        let wasNotAllowed = state == .notAllowed
        state = BackgroundAgent.state
        isOn = state != .off
        // Allowed now: the agents of an older version can go.
        if wasNotAllowed, state == .on { model.rewriteAgent() }
    }

    private func set(_ on: Bool) {
        guard !isBusy, on != (state != .off) else { return }
        isBusy = true
        Task {
            do {
                try await model.setBackgroundUpdates(on)
                failure = nil
            } catch {
                failure = error.localizedDescription
            }
            isBusy = false
            look()
        }
    }
}
