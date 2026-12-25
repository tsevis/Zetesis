import Foundation

/// Books a person sent back from a topic's cart, kept per library by topic as the books' keys:
/// they are not gathered for that topic again.
enum SentBack {
    private static let key = "booksSentBackFromCarts"

    static func load(for library: URL) -> [String: Set<String>] {
        (all()[id(of: library)] ?? [:]).mapValues(Set.init)
    }

    static func add(_ books: [String], to topic: String, for library: URL) {
        save(load(for: library).merging([topic: Set(books)]) { $0.union($1) }, for: library)
    }

    /// The books sent back from `topic` may wait for it again.
    static func forget(_ topic: String, for library: URL) {
        save(load(for: library).filter { $0.key != topic }, for: library)
    }

    /// A topic keeps what was sent back from it under its new name.
    static func rename(_ topic: String, to name: String, for library: URL) {
        let kept = load(for: library)
        guard let books = kept[topic] else { return }
        save(kept.filter { $0.key != topic }.merging([name: books]) { $0.union($1) }, for: library)
    }

    private static func save(_ topics: [String: Set<String>], for library: URL) {
        let lists = topics.mapValues { $0.sorted() }
        UserDefaults.standard.set(all().merging([id(of: library): lists]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: [String: [String]]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String: [String]]] ?? [:]
    }

    private static func id(of library: URL) -> String {
        library.standardizedFileURL.path(percentEncoded: false)
    }
}
