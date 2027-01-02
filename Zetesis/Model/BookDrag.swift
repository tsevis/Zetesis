import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A book dragged from the results list, carried as plain text so no custom type has to be declared.
enum BookDrag {
    private static let prefix = "zetesis-book:"

    static func payload(_ id: Int64) -> String { prefix + String(id) }

    static func payload(_ ids: [Int64]) -> String { ids.map { payload($0) }.joined(separator: "\n") }

    /// The books in dropped text; anything that is not a dragged book is ignored.
    static func ids(in items: [String]) -> [Int64] {
        items.flatMap { $0.split(separator: "\n") }.compactMap { item in
            item.hasPrefix(prefix) ? Int64(item.dropFirst(prefix.count)) : nil
        }
    }
}

extension UTType {
    /// AnaZetesis looks for it by this name.
    static let zetesisBooks = UTType(exportedAs: "com.tsevis.zetesis.books")
}

/// Books in the hand, as they are dragged: for the shelves of this app as text, and for AnaZetesis with the library they are of.
struct HeldBooks: Encodable, Equatable, Sendable, Transferable {
    let library: String
    let ids: [Int64]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .zetesisBooks) { try JSONEncoder().encode($0) }
        ProxyRepresentation { BookDrag.payload($0.ids) }
    }
}
