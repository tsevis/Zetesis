import CryptoKit
import Foundation

/// Finds the files of private books again after they were moved or renamed while nobody looked. It reads the disk.
struct PrivateTrail: Sendable {
    let collection: PrivateCollection
    /// Where a file of the index is.
    let place: @Sendable (String) -> URL

    /// `isWhole` is false when some file could not be looked at, so that it is not known what it holds.
    struct Found: Sendable { let books: [Int64: [FileMark]], isWhole: Bool }

    /// The books that hold a file of a private one whose place is empty now.
    func found(among books: [Book]) -> Found { look(for: Set(collection.lost(among: books).flatMap { $0.marks ?? [] }), among: books) }

    /// The books that hold what a private one held, where its place has another file now.
    func replaced(by now: [String: [FileMark]], among books: [Book]) -> Found {
        look(for: Set(collection.entries.flatMap { entry -> [FileMark] in
            guard let before = entry.marks, let marks = now[entry.key], Set(before).isDisjoint(with: marks) else { return [] }
            return before
        }), among: books)
    }

    private func look(for wanted: Set<FileMark>, among books: [Book]) -> Found {
        guard !wanted.isEmpty else { return Found(books: [:], isWhole: true) }
        let sizes = Set(wanted.map(\.size)), known = Set(collection.entries.map(\.key))
        var found: [Int64: [FileMark]] = [:], isWhole = true
        for book in books where !known.contains(book.key) {
            var marks: [FileMark] = []
            for file in files(of: book) {
                let size = FileMark.size(of: file)
                guard size.map(sizes.contains) ?? true else { continue }
                if let mark = FileMark(of: file) { marks.append(mark) } else { isWhole = false }
            }
            if !wanted.isDisjoint(with: marks) { found[book.id] = marks }
        }
        return Found(books: found, isWhole: isWhole)
    }

    /// What the files of the books hold, by their places. A file that cannot be read says nothing.
    func marks(of books: [Book]) -> [String: [FileMark]] {
        Dictionary(books.map { ($0.key, files(of: $0).compactMap { FileMark(of: $0) }) }) { first, _ in first }.filter { !$0.value.isEmpty }
    }

    /// Changes when there is something new to look at; nil when nothing is lost.
    func state(of books: [Book], in library: String) -> String? {
        let lost = collection.lost(among: books).flatMap { $0.marks ?? [] }.map { $0.digest.base64EncodedString() }
        guard !lost.isEmpty else { return nil }
        let all = [library] + lost.sorted() + books.map(\.key).sorted()
        return Data(SHA256.hash(data: Data(all.joined(separator: "\n").utf8))).base64EncodedString()
    }

    private func files(of book: Book) -> [URL] { (book.files + book.markdown).map(place) }
}
