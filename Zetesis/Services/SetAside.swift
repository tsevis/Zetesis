import Foundation

/// Copies a person chose not to keep, per library, as the books' keys. They only leave the shelves and
/// the search: their files stay where they are.
enum SetAside {
    private static let key = "copiesSetAside"

    static func load(for library: URL) -> Set<String> { Set(all()[id(of: library)] ?? []) }

    static func save(_ books: Set<String>, for library: URL) {
        UserDefaults.standard.set(all().merging([id(of: library): books.sorted()]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }

    private static func id(of library: URL) -> String {
        library.standardizedFileURL.path(percentEncoded: false)
    }
}
