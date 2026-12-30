import Foundation

/// A book a catalogue on the internet knows, before the library is asked about it.
struct Candidate: Sendable {
    let book: WindowBook
    /// What librarians filed it under.
    var subjects: [String] = []
    /// Its Dewey numbers.
    var numbers: [String] = []
    var isbns: [String] = []
    /// The headings that were asked about and it is filed under.
    var filed: [String] = []

    /// What it is about, for comparing it with the library's books. The headings say more than the title alone.
    var description: String {
        String((book.title + ". " + subjects.prefix(Self.headings).joined(separator: "; ")).prefix(Self.longest))
    }

    /// It is on so many courses' lists, and filed under what was asked: it needs no book of the library to name it.
    var isCore: Bool { !filed.isEmpty && book.courses >= WindowJudge.coreCourses }

    private static let headings = 12, longest = 600
}

/// The library's word on a book (EngineSwift/Vouching.swift): which of its books name it.
struct Vouched: Decodable, Sendable {
    let id: String
    let count: Int
    let books: [LibraryReport.Mention]
}

/// The question to the library about a book.
struct VouchQuestion: Encodable, Sendable {
    let id: String, title: String, author: String, isbns: [String]
    /// Enough courses assign it for the library to be asked only whether it has it.
    let taught: Bool

    init(_ candidate: Candidate) {
        (id, title, author) = (candidate.book.id, candidate.book.title, candidate.book.author)
        (isbns, taught) = (candidate.isbns, candidate.isCore)
    }
}
