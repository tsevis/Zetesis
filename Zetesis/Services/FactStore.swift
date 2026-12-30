import Foundation
import os

/// What is read off a book's own pages, as a code: its language, or the country of its publisher.
enum BookFact: String, Sendable {
    case language = "Languages", country = "Countries"

    func name(of code: String) -> String {
        switch self {
        case .language: code.isEmpty ? String(localized: "Unknown Language") : AppLanguage.name(of: code)
        case .country: code.isEmpty ? String(localized: "Unknown Country") : AppLanguage.name(ofCountry: code)
        }
    }
}

/// What each book was found to be, kept per library: reading the pages for it takes a while.
enum FactStore {
    struct Entry: Codable, Sendable {
        let code: String
        /// How many pages it had: a book that was read anew, as after text recognition, is asked again.
        let pages: Int
    }

    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "facts")

    /// By the books' keys.
    static func load(_ fact: BookFact, for library: URL) -> [String: Entry] {
        guard let data = try? Data(contentsOf: file(fact, for: library)) else { return [:] }
        do {
            return try JSONDecoder().decode([String: Entry].self, from: data)
        } catch {
            log.error("the \(fact.rawValue, privacy: .public) could not be read: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    static func save(_ entries: [String: Entry], as fact: BookFact, for library: URL) {
        do {
            try FileManager.default.createDirectory(at: file(fact, for: library).deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: file(fact, for: library), options: .atomic)
        } catch {
            log.error("the \(fact.rawValue, privacy: .public) could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func file(_ fact: BookFact, for library: URL) -> URL {
        LibraryLocation.supportFolder.appending(path: fact.rawValue, directoryHint: .isDirectory)
            .appending(path: OpenWeb.name(of: library.standardizedFileURL) + ".json")
    }
}

/// Reads a few pages of a book from the index, on a connection of its own: a search never waits for it.
struct FactReader {
    private static let opening = 3000
    private let connection: SQLiteConnection

    init(database: URL) throws { connection = try SQLiteConnection(readOnly: database) }

    func tell(_ fact: BookFact, of book: Book) throws -> String {
        switch fact {
        case .language: try language(of: book)
        case .country: BookCountry.of(name: "\(book.title) \(book.author)", front: try pages(of: book, "ASC", BookCountry.front),
                                      back: try pages(of: book, "DESC", BookCountry.back))
        }
    }

    private func pages(of book: Book, _ order: String, _ count: Int) throws -> [String] {
        let range = PageID.range(of: book.id)
        var pages: [String] = []
        try connection.query("SELECT unz(z) FROM pages WHERE id BETWEEN ? AND ? ORDER BY id \(order) LIMIT \(count)",
                             [.int(range.lowerBound), .int(range.upperBound)]) { pages.append($0.text(0)) }
        return pages
    }

    private func language(of book: Book) throws -> String {
        let range = PageID.range(of: book.id)
        let ends: [SQLValue] = [.int(range.lowerBound), .int(range.upperBound)]
        guard case .int(let first)? = try connection.scalar("SELECT min(id) FROM pages WHERE id BETWEEN ? AND ?", ends),
              case .int(let last)? = try connection.scalar("SELECT max(id) FROM pages WHERE id BETWEEN ? AND ?", ends) else {
            return BookLanguage.of(title: book.title) { _ in [] }
        }
        return try BookLanguage.of(title: book.title) { count in
            try BookLanguage.places(count, from: first, to: last).compactMap { id in
                guard case .text(let text)? = try connection.scalar(
                    "SELECT substr(unz(z), 1, \(Self.opening)) FROM pages WHERE id = ?", [.int(id)]) else { return nil }
                return text
            }
        }
    }
}
