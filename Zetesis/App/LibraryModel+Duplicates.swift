import Foundation

/// The copies of one book: where they are shown, which to keep, and keeping it.
extension LibraryModel {
    var twins: Twins { reportDesk.twins(books: booksByID, revision: booksRevision) }

    func copies(of group: LibraryReport.DuplicateGroup) -> [Book] { group.books.compactMap { booksByID[$0] } }

    /// Reads the files of a group's copies; `first`, before the groups that are only in view.
    func readCopies(of group: LibraryReport.DuplicateGroup, first isFirst: Bool = false) {
        if let library { copyDesk.read(copies(of: group), in: library, first: isFirst) }
    }

    /// Which copy to keep, by what their files told so far.
    func choice(among group: LibraryReport.DuplicateGroup) -> CopyChoice {
        CopyChoice.make(group.kind, known(of: group))
    }

    private func known(of group: LibraryReport.DuplicateGroup) -> [CopyChoice.Copy] {
        copies(of: group).map { book in
            CopyChoice.Copy(id: book.id, isFiledByHand: !book.autoTopic && !Topic.isUnsorted(book.topic),
                            facts: copyDesk.facts[book.key], formats: book.formats)
        }
    }

    // MARK: - All of the rack at once

    /// Reads the files of every group, also of those that were not in view.
    func readAllCopies() {
        if let library { copyDesk.readAll(twins.groups.flatMap(copies), in: library) }
    }

    /// How many of the rack's copies have been read, and how many there are.
    var copiesRead: (done: Int, all: Int) {
        let books = twins.groups.flatMap(copies)
        return (books.count(where: copyDesk.isSettled), books.count)
    }

    var suggestedCopies: SuggestedCopies {
        SuggestedCopies.of(twins.groups.map { .init(kind: $0.kind, copies: known(of: $0)) })
    }

    func keep(_ suggested: SuggestedCopies) {
        guard let library else { return }
        let mover = mover(for: library)
        // Just before the others go, the copy that stays is looked for once more.
        let sure = suggested.decisions.filter { booksByID[$0.keep].map(mover.isThere) ?? false }
        setCopiesAside(sure.flatMap(\.others).compactMap { booksByID[$0] }, named: String(localized: "Keep All Suggested"))
        keptNotFound = suggested.decisions.count - sure.count
    }

    // MARK: - One group

    /// Keeps one copy: the others leave the shelves and the search, and their files go to `_Duplicates`,
    /// where the person deletes them or takes them elsewhere. A copy that cannot go whole only leaves the shelves.
    func keep(_ book: Book, of group: LibraryReport.DuplicateGroup) {
        guard let library else { return }
        guard mover(for: library).isThere(book) else {
            (copiesNotMoved, keptNotFound) = (0, 1)
            return
        }
        setCopiesAside(copies(of: group).filter { $0.id != book.id }, named: String(localized: "Keep One Copy"))
    }

    private func setCopiesAside(_ others: [Book], named name: String) {
        guard let library, !others.isEmpty else { return }
        let all = Array(booksByID.values) + asideBooks + lockedBooks
        let mover = mover(for: library)
        let planned = others.map { AsideFolder.Copy(key: $0.key, moves: mover.plan(for: $0, among: all)) }.filter { !$0.moves.isEmpty }
        // A record without its files, as a crash leaves it, does not keep a copy from going.
        movedAside.removeAll { planned.contains($0) && !mover.holds($0) }
        let going = planned.filter { !movedAside.contains($0) }
        putAside(setAside.union(others.map(\.key)), moved: movedAside + going, named: name)
        let gone = Set(movedAside.map(\.key))
        copiesNotMoved = others.filter { !gone.contains($0.key) }.count
    }

    /// The copies come back: those that Zetesis moved to `_Duplicates` to where they were, and all of them to the shelves.
    func bringBackCopies() { putAside([], moved: [], named: String(localized: "Bring Back the Copies")) }

    /// The folders `_Duplicates` of the library that are there.
    var asideFolders: [URL] { library.map { mover(for: $0).places } ?? [] }

    private func mover(for library: URL) -> AsideMover { AsideMover(library: library, folders: LibraryFolders.load(for: library)) }

    /// Sets `keys` aside, with the copies of `target` in `_Duplicates` and no other; ⌘Z puts both as they were.
    private func putAside(_ keys: Set<String>, moved target: [AsideFolder.Copy], named name: String) {
        guard let library else { return }
        let before = (keys: setAside, moved: movedAside)
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                if model.library == library { model.putAside(before.keys, moved: before.moved, named: name) }
            }
        }
        undoManager?.setActionName(name)
        // What is about to go is written down first: were the app to stop midway, it could still bring all of it back.
        MovedAside.save(movedAside + target.filter { !movedAside.contains($0) }, for: library)
        movedAside = mover(for: library).settle(movedAside, as: target)
        // A copy that could not come back stays off the shelves: its file is not where the index has it.
        let aside = keys.union(movedAside.filter { !target.contains($0) }.map(\.key))
        (copiesNotMoved, keptNotFound) = (0, 0)
        MovedAside.save(movedAside, for: library)
        SetAside.save(aside, for: library)
        leaveAside(aside)
    }
}
