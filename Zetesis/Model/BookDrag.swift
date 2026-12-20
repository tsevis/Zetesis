import Foundation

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
