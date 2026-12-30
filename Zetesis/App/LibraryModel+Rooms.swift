import Foundation

/// Going from room to room, and from one topic's shelf to the next.
extension LibraryModel {
    /// The room on screen. What a search finds stands on the shelves; in the galaxy it lights up where it is.
    var room: Room { isQuerying && !isUnderStars ? .shelves : shelf.room }
    private var isUnderStars: Bool { shelf == .galaxy && table.showsGalaxy }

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
        shelf.room == room ? shelf : visits.place(in: room, topics: topics.map(\.name))
    }

    /// Goes to a place, with nothing in hand and the labels put back in their row.
    func go(to place: Shelf) {
        showsAllTopics = false
        guard place != shelf else { return }
        selectedBookIDs = []
        shelf = place
    }

    /// The shelf of the next topic, or of the one before.
    func walk(by step: Int) { go(to: TopicWalk.shelf(from: shelf, by: step, topics: topics.map(\.name))) }

    /// How much waits for the person's word in the room where books are sorted.
    var waitingCount: Int { suggestionCount + twins.groups.count }
}
