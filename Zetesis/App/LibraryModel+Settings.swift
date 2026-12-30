import Foundation

/// The pages of Settings, which take the main window: a drawer of the card catalogue for each.
enum SettingsPage: CaseIterable {
    case library, look, updates, meaning, language, help
}

extension LibraryModel {
    /// Updates by macOS while the app is closed.
    func setBackgroundUpdates(_ on: Bool) async throws {
        guard let library else { return }
        try await BackgroundAgent.set(on, library: library)
    }

    func setTopicFolders(_ on: Bool) {
        guard let library, on != LibraryLocation.keepsTopicFolders(in: library) else { return }
        LibraryLocation.setKeepsTopicFolders(on)
        rewriteAgent()
        if on { updater.run(now: true) }
    }

    func setPreparesMeaning(_ on: Bool) {
        guard on != EmbeddingTools.isPrepared else { return }
        EmbeddingTools.isPrepared = on
        refreshMeaningTools()
        rewriteAgent()
        if on {
            updater.run(now: true)
        } else if updater.phase == .meaning {
            updater.stop()
        }
    }

    /// The updates while the app is closed are made with the choices noted for them: noted again when one changes.
    func rewriteAgent() {
        guard BackgroundAgent.state != .off else { return }
        Task {
            do {
                try await setBackgroundUpdates(true)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
