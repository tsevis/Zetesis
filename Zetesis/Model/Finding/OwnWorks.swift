import Foundation

/// The library's own books and papers, to tell which of the works that are found it has.
struct OwnWorks: Sendable {
    private let works: [(book: Int64, known: FoundWork.Known)]

    init(_ works: [(book: Int64, work: FoundWork)]) { self.works = works.map { ($0.book, FoundWork.Known($0.work)) } }

    /// The book of the library that is this work.
    func book(of work: FoundWork) -> Int64? {
        let known = FoundWork.Known(work)
        return works.first { $0.known.isSame(as: known) }?.book
    }
}
