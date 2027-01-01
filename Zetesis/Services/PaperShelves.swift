import Foundation

/// The topics whose papers stand on their shelf with the books, while the other papers are kept apart.
enum PaperShelves {
    static func load(for library: URL) -> Set<String> { Set(DecisionStore.standard.load(.paperShelves, for: library) ?? [String]()) }

    static func set(_ isOn: Bool, _ topic: String, for library: URL) {
        let others = load(for: library).subtracting([topic])
        save(isOn ? others.union([topic]) : others, for: library)
    }

    /// A topic keeps it under its new name.
    static func rename(_ topic: String, to name: String, for library: URL) {
        let kept = load(for: library)
        if kept.contains(topic) { save(kept.subtracting([topic]).union([name]), for: library) }
    }

    private static func save(_ topics: Set<String>, for library: URL) { DecisionStore.standard.keep(topics.sorted(), as: .paperShelves, for: library) }
}
