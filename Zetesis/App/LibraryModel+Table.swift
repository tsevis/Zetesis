import Foundation

/// A book in the middle of the round table, with its company.
extension LibraryModel {
    /// The books that a table is laid for unasked: those with most company, a different one each day.
    private static let guests = 40
    /// Of the books most like the host, how many are asked for: some of them sit elsewhere already.
    private static let alikeAsked = 30
    private static let day = 86_400.0

    /// The table was laid from this.
    struct TableStamp: Hashable {
        let host: Int64?, books: Int, report: Int, hasVectors: Bool
    }

    var tableStamp: TableStamp {
        TableStamp(host: table.trail.host, books: booksRevision, report: reportDesk.revision, hasVectors: desk.hasVectors)
    }

    /// Goes to the table with a book, from any room.
    func putOnTheTable(_ book: Book) {
        searchText = ""
        table.showsGalaxy = false
        go(to: .galaxy)
        table.seat(book.id)
    }

    /// Puts another book in the middle, one that has company.
    func surpriseAtTheTable() {
        if let guest = Company.sociable(in: reportDesk.report, books: booksByID).filter({ $0 != table.trail.host }).randomElement()
            ?? booksByID.keys.filter({ $0 != table.trail.host }).randomElement() { table.seat(guest) }
    }

    /// Finds the company of the book in the middle; of one that suits the day, when there is none.
    func companyAtTheTable() async -> Company? {
        guard let host = table.trail.host.flatMap({ booksByID[$0]?.id }) ?? guestOfTheDay else { return nil }
        let books = booksByID, report = reportDesk.report
        let alike = await desk.similar(to: host, limit: Self.alikeAsked)
        return await Task.detached(priority: .userInitiated) { Company.of(host, among: books, report: report, alike: alike) }.value
    }

    private var guestOfTheDay: Int64? {
        let guests = Company.sociable(in: reportDesk.report, books: booksByID).prefix(Self.guests)
        guard !guests.isEmpty else { return booksByID.keys.min() }
        return guests[Int(Date.now.timeIntervalSince1970 / Self.day) % guests.count]
    }
}
