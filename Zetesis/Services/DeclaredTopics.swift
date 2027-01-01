import Foundation

/// Topics made by hand, kept per library. The engine learns of a topic only when a
/// book is filed under it (topics.json), so the empty ones are remembered here.
enum DeclaredTopics {
    static func load(for library: URL) -> [String] { DecisionStore.standard.load(.declaredTopics, for: library) ?? [] }

    static func save(_ topics: [String], for library: URL) { DecisionStore.standard.keep(topics, as: .declaredTopics, for: library) }
}
