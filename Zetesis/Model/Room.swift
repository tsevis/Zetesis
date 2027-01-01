import Foundation

/// What of the library is looked at: a place in one of its rooms.
enum Shelf: Hashable, Sendable {
    /// All of it from afar.
    case library
    case all, recent, unchecked
    case topic(String)
    /// The books in a language, by its code; empty for those whose language nobody can tell.
    case language(String)
    /// Everything one person wrote, by the key of `Bonds.Person`.
    case author(String)
    /// The books published in a country, by its two letters; empty for those of which nobody can tell.
    case country(String)
    /// The books behind the password, while it is open.
    case privateBooks
    case study
    /// The shop window, every book the library cites and lacks, what the person finds on the internet, and what they want.
    case window, lacking, finding, wanted
    case galaxy
    /// The books on the countries that published them.
    case globe
    /// What waits for the person's word: books without a sure topic, copies, and books that must become PDF first.
    case suggestions, duplicates, formats

    /// The room this place is in.
    var room: Room {
        switch self {
        case .library: .library
        case .all, .recent, .unchecked, .privateBooks, .topic, .language, .author, .country: .shelves
        case .study: .study
        case .window, .lacking, .finding, .wanted: .window
        case .galaxy: .galaxy
        case .globe: .globe
        case .suggestions, .duplicates, .formats: .sorting
        }
    }

    /// The topic the shop window opens on for a person who comes from here; nil leaves it as it was.
    var topicForWindow: String? {
        guard case .topic(let name) = self, !Topic.isUnsorted(name) else { return nil }
        return name
    }

    /// Where a search looks from here. The places that hold no books of the library's own, or only
    /// some to decide on, look through all of it.
    /// - Parameter amongStars: the room of the table shows the galaxy, where what is found lights up.
    func searched(amongStars: Bool) -> Shelf {
        switch room {
        case .shelves, .study: self
        case .galaxy: amongStars ? self : .all
        case .library, .window, .sorting, .globe: .all
        }
    }
}

/// The rooms, in the order they stand beside each other.
enum Room: Int, CaseIterable, Identifiable, Sendable {
    case library, shelves, study, window, galaxy, sorting, globe

    var id: Self { self }

    /// Where one stands on entering for the first time.
    var entrance: Shelf {
        switch self {
        case .library: .library
        case .shelves: .all
        case .study: .study
        case .window: .window
        case .galaxy: .galaxy
        case .sorting: .suggestions
        case .globe: .globe
        }
    }
}

/// Where the person was last in each room, to find it as it was left.
struct RoomVisits: Equatable, Sendable {
    private var last: [Room: Shelf] = [:]

    func visiting(_ shelf: Shelf) -> RoomVisits {
        var visits = self
        visits.last[shelf.room] = shelf
        return visits
    }

    /// The place to go back to in a room. A topic that is gone since leaves its room's entrance.
    func place(in room: Room, topics: [String]) -> Shelf {
        guard let shelf = last[room] else { return room.entrance }
        if case .topic(let name) = shelf, !topics.contains(name) { return room.entrance }
        return shelf
    }
}

/// How the books stand on the shelves, and what the labels over them name.
enum Arrangement: String, CaseIterable, Identifiable, Sendable {
    case topic, language
    var id: Self { self }
}

/// The topics beside one on the shelves, in the order the library has them.
enum TopicWalk {
    /// The shelf `step` places on, going round at the ends; all the books stand before the first topic.
    static func shelf(from shelf: Shelf, by step: Int, topics: [String]) -> Shelf {
        self.shelf(from: shelf, by: step, places: [.all] + topics.map(Shelf.topic))
    }

    static func shelf(from shelf: Shelf, by step: Int, places: [Shelf]) -> Shelf {
        let at = places.firstIndex(of: shelf) ?? 0
        return places[((at + step) % places.count + places.count) % places.count]
    }
}
