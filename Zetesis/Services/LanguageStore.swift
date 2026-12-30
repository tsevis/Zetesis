import Foundation
import os

/// In which language each book was found to be, kept per library: reading the pages for it takes a while.
enum LanguageStore {
    struct Entry: Codable, Sendable {
        let code: String
        /// How many pages it had: a book that was read anew, as after text recognition, is asked again.
        let pages: Int
    }

    private static let folder = LibraryLocation.supportFolder.appending(path: "Languages", directoryHint: .isDirectory)
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "languages")

    /// By the books' keys.
    static func load(for library: URL) -> [String: Entry] {
        guard let data = try? Data(contentsOf: file(for: library)) else { return [:] }
        do {
            return try JSONDecoder().decode([String: Entry].self, from: data)
        } catch {
            log.error("the languages could not be read: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    static func save(_ entries: [String: Entry], for library: URL) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: file(for: library), options: .atomic)
        } catch {
            log.error("the languages could not be kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func file(for library: URL) -> URL { folder.appending(path: OpenWeb.name(of: library.standardizedFileURL) + ".json") }
}

/// Reads a few pages of a book from the index, on a connection of its own: a search never waits for it.
struct LanguageReader {
    private static let opening = 3000
    private let connection: SQLiteConnection

    init(database: URL) throws { connection = try SQLiteConnection(readOnly: database) }

    func language(of book: Book) throws -> String {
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
