import Foundation

/// What the voice reads from: the pages of a book, in order.
struct SpokenBook {
    let count: Int
    /// The text of a page, from 1; nil where it cannot be read.
    let text: @MainActor (Int) async -> String?

    /// A book whose pages could not be read has none.
    func holds(_ page: Int) -> Bool { page >= 1 && page <= count }
}
