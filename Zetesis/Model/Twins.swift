import Foundation

/// The groups of copies still to be looked at, and the group each of their books is in.
struct Twins: Sendable {
    /// Without the editions: a book in two editions is two books.
    let groups: [LibraryReport.DuplicateGroup]
    /// A book's group, as its place in `groups`. A book in two groups counts in the first.
    let groupOf: [Int64: Int]

    static let none = Twins(groups: [])

    init(groups: [LibraryReport.DuplicateGroup]) {
        let groups = groups.filter { $0.kind != .edition }
        self.groups = groups
        groupOf = Dictionary(groups.enumerated().flatMap { index, group in group.books.map { ($0, index) } }) { first, _ in first }
    }
}
