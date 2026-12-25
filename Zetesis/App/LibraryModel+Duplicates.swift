import Foundation

/// The copies of one book: where they are shown, which to keep, and keeping it.
extension LibraryModel {
    /// The rack of duplicates is its own view, like Suggestions and My Library.
    var isShowingRack: Bool { shelf == .duplicates && !isQuerying && engine != nil }

    var twins: Twins { reportDesk.twins(books: booksByID, revision: booksRevision) }

    func copies(of group: LibraryReport.DuplicateGroup) -> [Book] { group.books.compactMap { booksByID[$0] } }

    /// Reads the files of a group's copies; `first`, before the groups that are only in view.
    func readCopies(of group: LibraryReport.DuplicateGroup, first isFirst: Bool = false) {
        if let library { copyDesk.read(copies(of: group), in: library, first: isFirst) }
    }

    /// Which copy to keep, by what their files told so far.
    func choice(among group: LibraryReport.DuplicateGroup) -> CopyChoice {
        CopyChoice.make(group.kind, copies(of: group).map { book in
            CopyChoice.Copy(id: book.id, isFiledByHand: !book.autoTopic && !Topic.isUnsorted(book.topic),
                            facts: copyDesk.facts[book.key])
        })
    }

    /// Keeps one copy: the others leave the shelves and the search. Their files stay where they are.
    func keep(_ book: Book, of group: LibraryReport.DuplicateGroup) {
        let others = copies(of: group).filter { $0.id != book.id }.map(\.key)
        putAside(setAside.union(others), named: String(localized: "Keep One Copy"))
    }

    func bringBackCopies() { putAside([], named: String(localized: "Bring Back the Copies")) }

    private func putAside(_ keys: Set<String>, named name: String) {
        guard let library else { return }
        let before = setAside
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                if model.library == library { model.putAside(before, named: name) }
            }
        }
        undoManager?.setActionName(name)
        SetAside.save(keys, for: library)
        leaveAside(keys)
    }
}
