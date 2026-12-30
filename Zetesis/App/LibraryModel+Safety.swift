import Foundation

extension LibraryModel {
    /// Keeps a copy of the topics and the choices, if they changed. Its failure must not get in the way of anything.
    func keepSafetyCopy() {
        guard let library else { return }
        Task {
            do { try await SafetyCopyStore.keep(for: library) } catch { errorMessage = error.localizedDescription }
        }
    }

    /// Topics and choices as they were in a copy.
    func goBack(to copy: SafetyCopy) async throws {
        guard let library else { return }
        // A change on its way to the engine would arrive after the copy, and be the only one left of the new ones.
        await topicWrites?.value
        try await SafetyCopyStore.goBack(to: copy, for: library)
        privacy.reload()
        guard library == self.library else { return }
        reload()
    }

    /// The index cannot be read: the engine looks it through, and puts the last sound copy in its place.
    func mendIndex(after error: any Error) {
        guard (error as? SQLiteError)?.isDamage == true else { return }
        updater.mendIndex()
    }
}
