import Foundation

/// Copies a person chose not to keep, per library, as the books' keys. They leave the shelves and the
/// search at once; their files go to `_Duplicates` (AsideFolder), and the engine drops them at its next update.
enum SetAside {
    static func load(for library: URL) -> Set<String> { Set(DecisionStore.standard.load(.setAside, for: library) ?? [String]()) }

    static func save(_ books: Set<String>, for library: URL) { DecisionStore.standard.keep(books.sorted(), as: .setAside, for: library) }
}

/// What Zetesis moved to `_Duplicates` for those copies, per library: it brings back these, and nothing else
/// that stands in a folder of that name.
enum MovedAside {
    /// A list that cannot be read is an empty one: the files stay in `_Duplicates`, for the person to move.
    static func load(for library: URL) -> [AsideFolder.Copy] { DecisionStore.standard.loadJSON(.movedAside, for: library) ?? [] }

    static func save(_ copies: [AsideFolder.Copy], for library: URL) { DecisionStore.standard.keepJSON(copies, as: .movedAside, for: library) }
}
