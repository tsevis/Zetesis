import Foundation

/// Topics: making, renaming, merging and removing them, moving books, and acting on suggestions.
/// Every move of books can be undone (⌘Z).
extension LibraryModel {
    /// Topics books can be sent to by name; "unsorted" is not one of them.
    var namedTopics: [String] { topics.map(\.name).filter { !Topic.isUnsorted($0) } }

    func count(inTopic name: String) -> Int { topics.first { $0.name == name }?.count ?? 0 }

    // MARK: - Suggestions

    /// Advice that still holds: an accepted or refused book leaves the list before it is worked out again.
    var suggestions: [TopicAdvice] { desk.advice.filter(stillHolds) }

    func stillHolds(_ advice: TopicAdvice) -> Bool {
        guard let book = booksByID[advice.book], book.autoTopic else { return false }
        return Topic.isUnsorted(book.topic) || advice.choices.first?.topic != book.topic
    }

    /// Groups that could have a topic of their own, without those the person said no to.
    var proposedGroups: [TopicGroup] {
        desk.groups.filter { group in
            let members = group.books.compactMap { booksByID[$0] }
            return members.allSatisfy { $0.topic == group.topic }
                && !TopicGroups.isDismissed(members.map(\.key), dismissed: dismissedGroups)
        }
    }

    /// Books compared so far and in all, while the engine compares the library's books.
    var comparing: (done: Int, total: Int)? { updater.phase == .books ? updater.describing : nil }

    var suggestionCount: Int { suggestions.count + proposedGroups.count + carts.count }

    /// Moves many books on the advice alone: they stay marked as sorted automatically.
    func acceptAll(_ advice: [TopicAdvice]) {
        move(advice.compactMap { advice in
            guard let book = booksByID[advice.book], let topic = advice.choices.first?.topic else { return nil }
            return TopicMove(key: book.key, topic: topic, auto: true)
        })
    }

    /// Puts everything that waits on a topic's cart on its shelf. Nobody looked at each book, so they
    /// stay marked as sorted automatically.
    func shelveCart(of topic: String) {
        move(cart(for: topic).map { TopicMove(key: $0.key, topic: topic, auto: true) })
    }

    /// The book's topic is right as it is, even when that is none.
    func keepTopic(of book: Book) {
        move([TopicMove(key: book.key, topic: book.topic, auto: false)])
    }

    func dismiss(_ group: TopicGroup) {
        guard let library else { return }
        DismissedGroups.add(group.books.compactMap { booksByID[$0]?.key }, for: library)
        dismissedGroups = DismissedGroups.load(for: library)
    }

    // MARK: - Topics

    /// Makes a topic that has no book yet and shows it; a name already in use shows that topic.
    func addTopic(_ name: String) {
        guard let library, let name = TopicList.cleaned(name) else { return }
        if let known = TopicList.existing(name, in: topics.map(\.name)) {
            shelf = .topic(known)
            return
        }
        declare(declaredTopics + [name], in: library)
        shelf = .topic(name)
    }

    /// Removes a topic made by hand. One that has books is dissolved or merged instead.
    func removeTopic(_ name: String) {
        guard let library, !booksByID.values.contains(where: { $0.topic == name }) else { return }
        declare(declaredTopics.filter { $0 != name }, in: library)
        leaveMissingShelf()
    }

    /// Gives a topic another name. The name of another topic merges the two.
    func renameTopic(_ name: String, to typed: String) {
        guard let cleaned = TopicList.cleaned(typed) else { return }
        let target = TopicList.existing(cleaned, in: topics.map(\.name).filter { $0 != name }) ?? cleaned
        guard target != name else { return }
        let wasShown = shelf == .topic(name)
        if let library {
            SentBack.rename(name, to: target, for: library)
            sentBack = SentBack.load(for: library)
            PaperShelves.rename(name, to: target, for: library)
            paperShelves = PaperShelves.load(for: library)
            window.learn(window.lessons.renaming(name, to: target), in: library)
        }
        let declared = declaredTopics.filter { $0 != name } + (declaredTopics.contains(name) ? [target] : [])
        move(TopicMove.renaming(name, to: target, books: Array(booksByID.values) + lockedBooks), declared: declared)
        if wasShown { shelf = .topic(target) }
    }

    /// Removes a topic with books in it: they go where `advice` is clear, the rest become unsorted.
    func dissolveTopic(_ name: String, advice: [TopicAdvice]) {
        move(TopicMove.dissolving(name, books: Array(booksByID.values), advice: advice,
                                  unsorted: Topic.unsortedName(in: topics.map(\.name))),
             declared: declaredTopics.filter { $0 != name })
    }

    // MARK: - Moving books

    /// Sets a book's topic by hand (no longer automatic) and lets the engine re-index it.
    func setTopic(_ topic: String, for book: Book) {
        setTopic(topic, for: [book])
    }

    /// Files books under a topic by hand in one write, then lets the engine re-index them once.
    func setTopic(_ name: String, for books: [Book]) {
        // Typed names are cleaned like the engine cleans them, and "history" files under an existing "History".
        guard !books.isEmpty else { return }
        let topic: String
        if Topic.isUnsorted(name) {
            topic = name
        } else {
            guard let cleaned = TopicList.cleaned(name) else { return }
            topic = TopicList.existing(cleaned, in: topics.map(\.name)) ?? cleaned
        }
        move(books.map { TopicMove(key: $0.key, topic: topic, auto: false) })
    }

    /// Books dropped on a topic.
    func fileDropped(_ ids: [Int64], under topic: String) -> Bool {
        let books = heldBooks(ids)
        file(books.filter { $0.topic != topic || $0.autoTopic }, on: topic)
        return !books.isEmpty
    }

    /// The books in the hand: a dragged book that is part of the selection brings the whole selection.
    func heldBooks(_ ids: [Int64]) -> [Book] {
        let dropped = Set(ids)
        return (dropped.isDisjoint(with: selectedBookIDs) ? dropped : dropped.union(selectedBookIDs)).compactMap { booksByID[$0] }
    }

    /// A book that is dragged, with the rest of the selection when it is part of it.
    func held(_ id: Int64) -> HeldBooks { held(selectedBookIDs.contains(id) ? [id] + selectedBookIDs.subtracting([id]).sorted() : [id]) }

    func held(_ ids: [Int64]) -> HeldBooks { HeldBooks(library: library?.path(percentEncoded: false) ?? "", ids: ids) }

    /// Shows the moves at once, has the engine write them, and registers the way back.
    private func move(_ asked: [TopicMove], declared: [String]? = nil) {
        guard let library, !asked.isEmpty || declared != nil else { return }
        // A topic is written as its books already spell it (TopicList.spellings).
        let spelled = TopicList.spellings(of: booksByID.values.map(\.topic))
        let moves = asked.map { TopicMove(key: $0.key, topic: spelled[$0.topic] ?? $0.topic, auto: $0.auto) }
        let keys = Set(moves.map(\.key))
        let back = TopicMove.restoring((Array(booksByID.values) + lockedBooks).filter { keys.contains($0.key) })
        let declaredBefore = declaredTopics
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                guard model.library == library else { return }
                model.move(back, declared: declaredBefore)
            }
        }
        undoManager?.setActionName(String(localized: "Change Topics"))
        if let declared, declared != declaredTopics { declare(declared, in: library) }
        pendingTopics = pendingTopics.adding(moves)
        show(pendingTopics.shown(on: Array(booksByID.values)))
        leaveMissingShelf()
        guard !moves.isEmpty else { return }
        // One after the other: an undo must reach the engine after the change it undoes.
        topicWrites = Task { [previous = topicWrites] in
            await previous?.value
            do {
                try await TopicEditor.apply(moves, library: library)
                // The engine may have waited for its lock while another library was chosen.
                if self.library == library { updater.run(now: true) }
            } catch {
                guard self.library == library else { return }
                pendingTopics = pendingTopics.dropping(moves)
                await reopen(force: true)
                errorMessage = error.localizedDescription
            }
        }
    }

    private func declare(_ names: [String], in library: URL) {
        declaredTopics = names
        DeclaredTopics.save(names, for: library)
        listTopics()
    }

    private func leaveMissingShelf() {
        if case .topic(let name) = shelf, !topics.contains(where: { $0.name == name }) { shelf = .all }
    }
}
