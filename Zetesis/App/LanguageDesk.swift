import Foundation
import Observation
import os

/// In which language each book is. The index does not say: it is recognised from the books' own pages, once for each
/// book, behind everything else.
@MainActor @Observable
final class LanguageDesk {
    /// By the books' keys; a book that is not here was not read yet.
    private var codes: [String: String] = [:]
    /// How many of the books that had to be read are done; nil when none is left.
    private(set) var progress: (done: Int, total: Int)?
    @ObservationIgnored private var work: Task<Void, Never>?
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "languages")
    /// Books read before they are shown, and before they are kept.
    private static let shown = 50, kept = 500

    /// Empty while it is not known.
    func code(of book: Book) -> String { codes[book.key] ?? "" }

    static func name(of code: String) -> String {
        code.isEmpty ? String(localized: "Unknown Language") : AppLanguage.name(of: code)
    }

    func clear() {
        work?.cancel()
        (work, codes, progress) = (nil, [:], nil)
    }

    /// Takes what is known of these books and reads the rest.
    func read(_ books: [Book], library: URL, database: URL) {
        work?.cancel()
        progress = nil
        work = Task { [weak self] in
            let known = await Task.detached(priority: .utility) { LanguageStore.load(for: library) }.value
            guard !Task.isCancelled else { return }
            let left = books.filter { known[$0.key]?.pages != $0.pages }
            self?.codes = known.mapValues(\.code)
            if !left.isEmpty { await self?.recognise(left, known: known, library: library, database: database) }
        }
    }

    private func recognise(_ books: [Book], known: [String: LanguageStore.Entry], library: URL, database: URL) async {
        var entries = known, unsaved = 0
        progress = (0, books.count)
        for start in stride(from: 0, to: books.count, by: Self.shown) {
            let some = Array(books[start..<min(start + Self.shown, books.count)])
            do {
                let found = try await Self.languages(of: some, in: database)
                guard !Task.isCancelled else { return }
                entries.merge(found) { $1 }
            } catch {
                guard !Task.isCancelled else { return }
                // What was found so far stays; the next opening of the index goes on from there.
                Self.log.error("the languages could not be recognised: \(error.localizedDescription, privacy: .public)")
                break
            }
            codes = entries.mapValues(\.code)
            progress = (start + some.count, books.count)
            unsaved += some.count
            if unsaved >= Self.kept {
                await Self.keep(entries, for: library)
                guard !Task.isCancelled else { return }
                unsaved = 0
            }
        }
        progress = nil
        await Self.keep(entries, for: library)
    }

    private nonisolated static func languages(of books: [Book], in database: URL) async throws -> [String: LanguageStore.Entry] {
        try await Task.detached(priority: .utility) {
            let reader = try LanguageReader(database: database)
            return try books.reduce(into: [:]) { $0[$1.key] = .init(code: try reader.language(of: $1), pages: $1.pages) }
        }.value
    }

    private nonisolated static func keep(_ entries: [String: LanguageStore.Entry], for library: URL) async {
        await Task.detached(priority: .utility) { LanguageStore.save(entries, for: library) }.value
    }
}
