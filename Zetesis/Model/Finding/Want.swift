import Foundation

/// A work the person wants, with a word of their own on it.
struct Want: Codable, Hashable, Identifiable, Sendable {
    let work: FoundWork
    var note = ""
    let added: Date
    var id: String { work.id }
}
