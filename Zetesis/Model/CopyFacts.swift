import Foundation

/// What a file tells of the copy it holds, read without reading the book.
struct CopyFacts: Hashable, Sendable {
    enum Make: Hashable, Sendable {
        /// Pages set from the publisher's text: sharp at any size.
        case typeset
        /// Pages that are pictures of paper, at about so many dots to the inch.
        case scan(dpi: Int, isColour: Bool)
        /// Not a PDF, or one whose pages could not be looked at.
        case unknown
    }

    let bytes: Int64
    let pages: Int
    let make: Make
    /// When the file was made: as the file says, else as the disk does.
    let made: Date?

    var dpi: Int? { if case .scan(let dpi, _) = make { dpi } else { nil } }
    var isTypeset: Bool { make == .typeset }
    var isColourScan: Bool { if case .scan(_, true) = make { true } else { false } }
    var year: Int? { made.map { Calendar(identifier: .gregorian).component(.year, from: $0) } }
}
