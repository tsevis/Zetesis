import Foundation

/// Copies a person chose not to keep, per library, as the books' keys. They leave the shelves and the
/// search at once; their files go to `_Duplicates` (AsideFolder), and the engine drops them at its next update.
enum SetAside {
    private static let key = "copiesSetAside"

    static func load(for library: URL) -> Set<String> { Set(all()[id(of: library)] ?? []) }

    static func save(_ books: Set<String>, for library: URL) {
        UserDefaults.standard.set(all().merging([id(of: library): books.sorted()]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }

    fileprivate static func id(of library: URL) -> String {
        library.standardizedFileURL.path(percentEncoded: false)
    }
}

/// What Zetesis moved to `_Duplicates` for those copies, per library: it brings back these, and nothing else
/// that stands in a folder of that name.
enum MovedAside {
    private static let key = "copiesMovedAside"

    /// A list that cannot be read is an empty one: the files stay in `_Duplicates`, for the person to move.
    static func load(for library: URL) -> [AsideFolder.Copy] {
        guard let data = all()[SetAside.id(of: library)] else { return [] }
        return (try? JSONDecoder().decode([AsideFolder.Copy].self, from: data)) ?? []
    }

    static func save(_ copies: [AsideFolder.Copy], for library: URL) {
        guard let data = try? JSONEncoder().encode(copies) else { return }
        UserDefaults.standard.set(all().merging([SetAside.id(of: library): data]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: Data] { UserDefaults.standard.dictionary(forKey: key) as? [String: Data] ?? [:] }
}
