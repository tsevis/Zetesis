import Foundation

/// Books put under another language by hand.
extension LibraryModel {
    /// - Parameter code: the language, nothing for an unknown one, or nil to go by what was recognised.
    func setLanguage(_ code: String?, for books: [Book]) {
        change(Dictionary(books.map { ($0.key, code) }) { first, _ in first })
    }

    /// Books dropped on the label of a language.
    func languageDropped(_ ids: [Int64], under code: String) -> Bool {
        let books = heldBooks(ids)
        setLanguage(code, for: books.filter { languages.code(of: $0) != code })
        return !books.isEmpty
    }

    private func change(_ changes: [String: String?]) {
        guard let library, !changes.isEmpty else { return }
        let back = languages.chosen.back(for: Array(changes.keys))
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                guard model.library == library else { return }
                model.change(back)
            }
        }
        undoManager?.setActionName(String(localized: "Change Language"))
        languages.chosen = languages.chosen.changed(changes)
        ChosenLanguagesStore.save(languages.chosen, for: library)
        // The last book of a language takes its shelf along.
        if case .language(let code) = shelf, !languageCodes.contains(code) { shelf = .all }
    }
}
