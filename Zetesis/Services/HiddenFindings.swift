import Foundation

/// Findings of My Library the person said no to, kept per library: missing titles by id, duplicates by
/// the keys of their books.
enum HiddenFindings {
    private static let key = "hiddenFindings"

    static func load(for library: URL) -> Set<String> { Set(all()[id(of: library)] ?? []) }

    static func save(_ findings: Set<String>, for library: URL) {
        let lists = all().merging([id(of: library): findings.sorted()]) { _, new in new }
        UserDefaults.standard.set(lists, forKey: key)
    }

    private static func all() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }

    private static func id(of library: URL) -> String {
        library.standardizedFileURL.path(percentEncoded: false)
    }
}
