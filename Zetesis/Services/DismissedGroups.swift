import Foundation

/// Proposed topics the person said no to, kept per library as the keys of the books each one held.
enum DismissedGroups {
    static func load(for library: URL) -> [Set<String>] { lists(library).map(Set.init) }

    static func add(_ books: [String], for library: URL) { DecisionStore.standard.keep(lists(library) + [books], as: .dismissedGroups, for: library) }

    private static func lists(_ library: URL) -> [[String]] { DecisionStore.standard.load(.dismissedGroups, for: library) ?? [] }
}
