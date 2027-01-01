import CoreTransferable
import Foundation

/// What can be dropped on a place for a book: a book of the library, or a file or a folder from the Finder.
enum ShelfDrop: Transferable {
    case file(URL), book(String)

    /// A file is asked for first: the Finder may send its name as plain text too.
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (url: URL) in ShelfDrop(url) })
        ProxyRepresentation(importing: { (text: String) in ShelfDrop.book(text) })
    }

    /// The text of a dragged book reads as an address as well, and comes as one.
    private init(_ url: URL) {
        self = url.isFileURL ? .file(url) : .book(url.absoluteString.removingPercentEncoding ?? url.absoluteString)
    }
}
