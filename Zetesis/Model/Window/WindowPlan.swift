import Foundation

/// What stands in the shop window for one topic: the book on the plinth, those beside it, and the free ones in front.
struct WindowPlan: Equatable, Sendable {
    let hero: WindowBook?
    let shelf: [WindowBook]
    let free: [WindowBook]
    /// Books that stood in the window and were downloaded: their places stay empty until the bell rings.
    let gaps: [WindowBook]
    /// Books of the topic that were not in the window yet, and wait in the shop.
    let waiting: Int
    /// Every book of the topic was seen, and these are the first of them again.
    let isAgain: Bool
    /// The topic has no other books than these.
    let isAll: Bool

    static let shelfCount = 6, freeCount = 6

    static let empty = WindowPlan(toBuy: [], scans: [], seen: [])

    /// `toBuy` and `scans` come best first. The books that were `seen` stay out, until every one of them was.
    /// Those `standing` in the window keep their places when others are found. What was `brought` home is in it no more.
    init(toBuy: [WindowBook], scans: [WindowBook], seen: [WindowBook], standing: [WindowBook] = [], brought: [WindowBook] = []) {
        let toBuy = Self.left(of: toBuy, without: brought), scans = Self.left(of: scans, without: brought), home = WorkNames(brought)
        gaps = standing.filter { home.place(of: $0) != nil }
        // The same work is known by other entries another day.
        let known = WorkNames(seen), places = WorkNames(standing)
        let new = (toBuy: toBuy.filter { known.place(of: $0) == nil }, scans: scans.filter { known.place(of: $0) == nil })
        isAgain = !seen.isEmpty && new.toBuy.isEmpty && new.scans.isEmpty
        // There are fewer free books than others: once all were seen, their round begins again by itself, with those away longest.
        let isCartAgain = !isAgain && new.scans.isEmpty
        // One that is found during that round waits for the next: those in the cart stay there.
        let cart = isCartAgain ? known.first(in: scans) : scans.filter { known.place(of: $0) == nil || places.place(of: $0) != nil }
        let round = isAgain ? (toBuy: toBuy, scans: scans) : (toBuy: new.toBuy, scans: cart)
        let wanted = places.first(in: round.toBuy), copies = places.first(in: round.scans)
        // When only free books are left, they have the window too.
        let glassGaps = wanted.isEmpty ? min(gaps.count, Self.shelfCount + 1) : 0
        let shown = Array((wanted.isEmpty ? copies : wanted).prefix(Self.shelfCount + 1 - glassGaps))
        hero = shown.first
        shelf = Array(shown.dropFirst())
        // A book already in the window does not stand in the cart too.
        let others = copies.filter { copy in !shown.contains { $0.isSameWork(as: copy) } }
        // No other takes an empty place; those that stand there stay, whatever was downloaded elsewhere.
        let staying = others.count { places.place(of: $0) != nil }
        free = Array(others.prefix(min(max(Self.freeCount - gaps.count + glassGaps, staying), Self.freeCount)))
        let inside = shown + free
        waiting = (wanted + (isCartAgain ? [] : copies)).count { book in !inside.contains { $0.id == book.id || $0.isSameWork(as: book) } }
        isAll = waiting == 0 && (seen.isEmpty || isAgain)
    }

    var books: [WindowBook] { [hero].compactMap(\.self) + shelf + free }
    /// What has a place in the window, also the places that downloaded books left empty.
    var places: [WindowBook] { books + gaps }
    /// The bell brings books that were not seen.
    var hasNext: Bool { waiting > 0 && !isAgain }

    /// The books that were not downloaded yet, under any of their entries.
    static func left(of books: [WindowBook], without brought: [WindowBook]) -> [WindowBook] {
        let home = WorkNames(brought)
        return books.filter { home.place(of: $0) == nil }
    }

    /// The books that were seen once these have been: none, when these were the last and the round begins again.
    func seen(after seen: [WindowBook]) -> [WindowBook] {
        guard waiting > 0 else { return [] }
        let now = WorkNames(books)
        return (isAgain ? [] : seen.filter { now.place(of: $0) == nil }) + books
    }

    /// The topic of the week, among those with a whole window to show; the person can choose another.
    static func topicOfTheWeek(_ counts: [String: Int], on date: Date, calendar: Calendar = .current) -> String? {
        let full = counts.filter { $0.value > shelfCount }
        let rich = (full.isEmpty ? counts : full).keys.sorted()
        guard !rich.isEmpty, let week = calendar.dateComponents([.weekOfYear], from: .distantPast, to: date).weekOfYear else { return nil }
        return rich[week % rich.count]
    }
}

/// Books by their works, whichever entry they stand under.
private struct WorkNames {
    private let ids: [String: Int]
    private let works: [WindowBook.Work]

    init(_ books: [WindowBook]) {
        ids = Dictionary(books.enumerated().map { ($1.id, $0) }) { first, _ in first }
        works = books.map(\.work)
    }

    func place(of book: WindowBook) -> Int? {
        if works.isEmpty { return nil }
        if let place = ids[book.id] { return place }
        let work = book.work
        return works.firstIndex { $0.isSame(as: work) }
    }

    /// These books first, in their order, then the others in theirs.
    func first(in books: [WindowBook]) -> [WindowBook] {
        let placed = books.map { (book: $0, place: place(of: $0)) }
        let own = placed.compactMap { one in one.place.map { (one.book, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
        return own + placed.filter { $0.place == nil }.map(\.book)
    }
}
