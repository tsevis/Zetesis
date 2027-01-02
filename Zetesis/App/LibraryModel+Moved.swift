import Foundation
import os

/// What a person said of a paper or of a book's language is kept by the book's place. When the file goes elsewhere the engine,
/// which knows files by what they hold, says where, and the word goes along.
extension LibraryModel {
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "decisions")

    /// Called when the books were read anew. Books with nothing said of them are not asked about, nor are the same ones twice
    /// for the same library: those that were deleted are never found.
    func followMoved() {
        guard let library else { return }
        let present = Set((asideBooks + lockedBooks + Array(booksByID.values)).map(\.key))
        let lost = study.record.keys.union(languages.chosen.codes.keys).subtracting(present)
        guard !present.isEmpty, !lost.isEmpty, soughtInVain?.lost != lost || soughtInVain?.present != present else { return }
        Task {
            do {
                let moves = try await EngineQuestion.ask("moved", lost.sorted(), library: library, as: [String: String].self)
                guard self.library == library else { return }
                guard !moves.isEmpty else { return soughtInVain = (lost, present) }
                // What is said now, for more may have been said meanwhile.
                let (record, chosen) = (study.record.following(moves), languages.chosen.following(moves))
                if record != study.record {
                    study.record = record
                    StudyStore.save(record, for: library)
                }
                if chosen != languages.chosen {
                    languages.chosen = chosen
                    ChosenLanguagesStore.save(chosen, for: library)
                }
            } catch { Self.log.error("books that were moved were not looked for: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
