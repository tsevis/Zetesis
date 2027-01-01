import Foundation

/// Findings of My Library the person said no to, kept per library: missing titles by id, duplicates by
/// the keys of their books.
enum HiddenFindings {
    static func load(for library: URL) -> Set<String> { Set(DecisionStore.standard.load(.hiddenFindings, for: library) ?? [String]()) }

    static func save(_ findings: Set<String>, for library: URL) { DecisionStore.standard.keep(findings.sorted(), as: .hiddenFindings, for: library) }
}
