import Testing

struct RoomTests {
    /// Catches a room that forgets where it was left, or that opens on a topic that no longer exists.
    @Test func aRoomIsFoundAsItWasLeft() {
        let visits = RoomVisits().visiting(.topic("Lace")).visiting(.duplicates).visiting(.galaxy)
        #expect(visits.place(in: .shelves, topics: ["Lace", "Mosaics"]) == .topic("Lace"))
        #expect(visits.place(in: .sorting, topics: []) == .duplicates)
        #expect(visits.place(in: .shelves, topics: ["Mosaics"]) == .all)
        #expect(visits.place(in: .study, topics: []) == .study)
    }

    /// Catches a window that opens on another topic than the shelf one comes from, or on the books that have none.
    @Test func theWindowOpensOnTheTopicOfTheShelf() {
        #expect(Shelf.topic("Lace").topicForWindow == "Lace")
        #expect(Shelf.topic(Topic.unsorted).topicForWindow == nil)
        #expect(Shelf.all.topicForWindow == nil)
    }

    /// Catches a search that finds nothing because it was typed before the shop window, which holds no book of the library.
    @Test func aSearchLooksWhereThereAreBooks() {
        for amongStars in [false, true] {
            #expect(Shelf.window.searched(amongStars: amongStars) == .all)
            #expect(Shelf.lacking.searched(amongStars: amongStars) == .all)
            #expect(Shelf.duplicates.searched(amongStars: amongStars) == .all)
            #expect(Shelf.topic("Lace").searched(amongStars: amongStars) == .topic("Lace"))
            #expect(Shelf.study.searched(amongStars: amongStars) == .study)
        }
    }

    /// Catches the name of the round table over what a search found in the whole library.
    @Test func aSearchFromTheRoundTableIsOfAllTheBooks() {
        #expect(Shelf.galaxy.searched(amongStars: false) == .all)
        #expect(Shelf.galaxy.searched(amongStars: true) == .galaxy)
    }

    /// Catches a walk that stops, or crashes, at the first or the last topic.
    @Test func theTopicsGoRound() {
        let topics = ["Lace", "Mosaics"]
        #expect(TopicWalk.shelf(from: .all, by: 1, topics: topics) == .topic("Lace"))
        #expect(TopicWalk.shelf(from: .topic("Mosaics"), by: 1, topics: topics) == .all)
        #expect(TopicWalk.shelf(from: .all, by: -1, topics: topics) == .topic("Mosaics"))
        #expect(TopicWalk.shelf(from: .all, by: -1, topics: []) == .all)
    }

    /// Catches a room that is left by one side of the house and come back to by the same.
    @Test func theWayBackIsTheWayThereTurnedRound() {
        let back: [RoomPlan.Way: RoomPlan.Way] = [.left: .right, .right: .left, .up: .down, .down: .up, .toRoof: .fromRoof, .fromRoof: .toRoof,
                                                  .nearer: .farther, .farther: .nearer]
        for hasStars in [false, true] {
            for from in Room.allCases {
                for to in Room.allCases where to != from && !(hasStars && Set([from, to]) == [.galaxy, .sorting]) {
                    let (there, here) = (RoomPlan.way(from: from, to: to, hasStars: hasStars), RoomPlan.way(from: to, to: from, hasStars: hasStars))
                    #expect(here == back[there], "\(from) to \(to)")
                }
            }
        }
    }
}

struct SortingDeckTests {
    private func advice(_ book: Int64, _ topic: String, isClear: Bool) -> TopicAdvice {
        TopicAdvice(book: book, choices: [TopicChoice(topic: topic, share: 0.9)], isClear: isClear)
    }

    /// Catches a table that empties, or keeps showing one book, once every book has been put off.
    @Test func booksPutOffComeRoundAgain() {
        let all = [advice(1, "Lace", isClear: false), advice(2, "Lace", isClear: true), advice(3, "Lace", isClear: true)]
        var later: [Int64] = [], seen: [Int64] = []
        for _ in 0..<5 {
            let deck = SortingDeck(all, later: later)
            guard let book = deck.current?.book else { break }
            seen.append(book)
            later = deck.puttingOff(book)
        }
        #expect(seen == [2, 3, 1, 2, 3])
    }

    /// Catches "Move All" taking along books whose topic is only a guess.
    @Test func onlyClearBooksGoTogether() {
        let deck = SortingDeck([advice(1, "Lace", isClear: true), advice(2, "Lace", isClear: false), advice(3, "Mosaics", isClear: true),
                                advice(4, "Lace", isClear: true)])
        #expect(deck.alike.map(\.book) == [1, 4])
    }
}
