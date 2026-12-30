import Foundation

/// Books changed only by the notes written in them (Engine/noted.py). The input is a JSON list of {"key", "before"}:
/// a book, and the size its file had before the notes went in. The text of such a book is what it was, so its
/// cache is kept, and the next update does not read it again.
enum Noted {
    struct NotUnderstood: LocalizedError {
        let what: String
        var errorDescription: String? { "\(what) is not in the form expected; no book was marked as read" }
    }

    static func run(_ input: Data, home: EngineHome) throws {
        let before = try sizes(input)
        guard !before.isEmpty, try !home.inventory.isMissing() else { return }
        guard let books = try JSONReader.read(home.inventory.contents()).array else { throw NotUnderstood(what: home.inventory.text) }
        for value in books {
            guard let book = value.object, let key = book["key"]?.string else { throw NotUnderstood(what: "a book of the inventory") }
            guard let size = before[ExactText(key)] else { continue }
            guard let files = names(in: book["files"]), let texts = names(in: book["md"]) else {
                throw NotUnderstood(what: "a book of the inventory")
            }
            try accept(key: ExactText(key), files: files + texts, before: size, home: home)
        }
    }

    private static func names(in list: JSONValue?) -> [String]? {
        guard let list = list?.array else { return nil }
        let names = list.compactMap(\.string)
        return names.count == list.count ? names : nil
    }

    private static func sizes(_ input: Data) throws -> [ExactText: Int64] {
        guard let given = try JSONReader.read(input).array else { throw NotUnderstood(what: "the list of books") }
        let pairs = try given.map { value in
            guard let one = value.object, let key = one["key"]?.string, let size = one["before"]?.integer else {
                throw NotUnderstood(what: "a book")
            }
            return (ExactText(key), size)
        }
        return Dictionary(pairs) { $1 }
    }

    /// Records the book's files, at the sizes they have now, as the ones its text was read from. Only when the notes
    /// are the whole of the change: the same files, one alone of another size now, and that one was, before the
    /// notes, of the size the text was read at. Any other book is left for the update to read.
    private static func accept(key: ExactText, files: [String], before: Int64, home: EngineHome) throws {
        let cache = TextCache(key: key, home: home), now = TextCache.sources(of: files, in: home.folders)
        guard cache.text.exists, let old = cache.readFrom(), old.map(\.path) == now.map(\.path) else { return }
        let changed = zip(old, now).filter { $0.size != $1.size }.map(\.0.size)
        if changed == [before] { try cache.record(now) }
    }
}
