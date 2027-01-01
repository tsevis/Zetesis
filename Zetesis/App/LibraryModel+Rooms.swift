import Foundation

/// Going from room to room, and from one topic's shelf to the next.
extension LibraryModel {
    /// The room on screen. What a search finds stands on the shelves; in the galaxy it lights up where it is.
    var room: Room { isQuerying && !isUnderStars ? .shelves : shelf.room }
    private var isUnderStars: Bool { shelf == .galaxy && table.showsGalaxy }

    /// Where a search looks, and what its title and its export name.
    var searchedShelf: Shelf { shelf.searched(amongStars: table.showsGalaxy) }
    /// The part of the library that was searched; nil for all of it, which the galaxy is too.
    var searchScope: String? { [.all, .galaxy].contains(searchedShelf) ? nil : shelfTitle }

    /// The rooms are not on screen: Settings or the guide is, or there is no library yet.
    var isCovered: Bool { settingsPage != nil || guide.isShown || library == nil }

    /// Puts away what stands before the rooms.
    func uncover() { (settingsPage, guide.isShown) = (nil, false) }

    /// Goes to a room, and to the place in it where the person was last.
    func enter(_ room: Room) {
        // The other rooms have nothing to show of a search.
        if room != .shelves, !(room == .galaxy && table.showsGalaxy) { searchText = "" }
        guard room != shelf.room else { return }
        if room == .window, let topic = shelf.topicForWindow, topics.contains(where: { $0.name == topic }) {
            // From a topic's shelf one comes to that topic's window, wherever in the room one was last.
            window.topic = topic
            go(to: .window)
        } else {
            go(to: place(in: room))
        }
    }

    /// Where one stands in a room, or stood last. What a room shows goes by this and not by `shelf`,
    /// which is already the next room's place while this one still slides out of view.
    func place(in room: Room) -> Shelf {
        let place = shelf.room == room ? shelf : visits.place(in: room, topics: topics.map(\.name))
        // Locked since: its shelf is not to be found.
        return place == .privateBooks && !privacy.isOpen ? .all : place
    }

    /// Goes to a place, with nothing in hand and the labels put back in their row.
    func go(to place: Shelf) {
        showsAllTopics = false
        guard place != shelf else { return }
        selectedBookIDs = []
        shelf = place
    }

    /// The shelf of the next label, a topic or a language, or of the one before.
    func walk(by step: Int) {
        let labels = arrangement == .topic ? topics.map { Shelf.topic($0.name) } : languageCodes.map(Shelf.language)
        go(to: TopicWalk.shelf(from: shelf, by: step, places: [.all] + labels))
    }

    /// Stands the books by topic or by language. Whoever is at a shelf of the other kind goes back to all the books.
    func arrange(by new: Arrangement) {
        guard new != arrangement else { return }
        showsAllTopics = false
        arrangement = new
        // Straight to the place: to pass by the shelf one was last at would bring its own labels back.
        switch place(in: .shelves) {
        case .topic, .language: go(to: .all)
        case let place: go(to: place)
        }
    }

    /// Everything a person wrote, on one shelf. A search is over: it would hide the books without its words.
    func showBooks(by author: String) {
        searchText = ""
        go(to: .author(author))
    }

    /// How many books there are in each language, or how many of them the search found.
    var countsByLanguage: [String: Int] {
        let books = isQuerying ? outcome.hits.map(\.book) : booksByTitle.filter(isShelved)
        return books.reduce(into: [:]) { $0[languages.code(of: $1), default: 0] += 1 }
    }

    /// The languages of the library, the one with most books first; last the books whose language is not known.
    var languageCodes: [String] {
        let counts = booksByTitle.reduce(into: [String: Int]()) { $0[languages.code(of: $1), default: 0] += 1 }
        return counts.sorted { ($0.key.isEmpty ? 1 : 0, -$0.value, $0.key) < ($1.key.isEmpty ? 1 : 0, -$1.value, $1.key) }.map(\.key)
    }

    /// How much waits for the person's word in the room where books are sorted.
    var waitingCount: Int { suggestionCount + twins.groups.count }
}
