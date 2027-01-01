import Foundation

/// The free books that were downloaded from the shop window, kept per library.
enum BroughtBooks {
    static func load(for library: URL) -> [BroughtBook] { DecisionStore.standard.loadJSON(.brought, for: library) ?? [] }

    static func save(_ books: [BroughtBook], for library: URL) { DecisionStore.standard.keepJSON(books, as: .brought, for: library) }
}
