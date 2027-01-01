import Foundation

/// A free book that was downloaded, and where it was put.
struct BroughtBook: Codable, Hashable, Identifiable, Sendable {
    let book: WindowBook
    let path: String

    var id: String { book.id }
    var file: URL { URL(filePath: path) }
}
