import Foundation

/// The books that were in the shop window already, by topic, kept per library: the next ones are others.
/// They are kept by title and author too, because the same work is found under other entries another day.
enum SeenBooks {
    static func load(for library: URL) -> [String: [WindowBook]] { DecisionStore.standard.loadJSON(.seenBooks, for: library) ?? [:] }

    static func save(_ books: [String: [WindowBook]], for library: URL) {
        DecisionStore.standard.keepJSON(books.filter { !$0.value.isEmpty }, as: .seenBooks, for: library)
    }
}
