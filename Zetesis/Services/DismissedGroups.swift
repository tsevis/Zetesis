import Foundation

/// Proposed topics the person said no to, kept per library as the keys of the books each one held.
enum DismissedGroups {
    private static let key = "dismissedTopicGroups"

    static func load(for library: URL) -> [Set<String>] {
        (all()[id(of: library)] ?? []).map(Set.init)
    }

    static func add(_ books: [String], for library: URL) {
        let lists = all()
        let kept = (lists[id(of: library)] ?? []) + [books]
        UserDefaults.standard.set(lists.merging([id(of: library): kept]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: [[String]]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [[String]]] ?? [:]
    }

    private static func id(of library: URL) -> String {
        library.standardizedFileURL.path(percentEncoded: false)
    }
}
