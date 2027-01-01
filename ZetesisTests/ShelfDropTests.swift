import CoreTransferable
import Foundation
import Testing

struct ShelfDropTests {
    private func dropped(_ provider: NSItemProvider) async throws -> ShelfDrop {
        try await withCheckedThrowingContinuation { done in
            _ = provider.loadTransferable(type: ShelfDrop.self) { done.resume(with: $0) }
        }
    }

    /// A file comes with its address as text too: taken for the text, it would be no book and the drop would do nothing.
    @Test func aFileThatComesWithTextIsAFile() async throws {
        let file = URL(filePath: "/tmp/a book.pdf"), provider = NSItemProvider()
        provider.registerObject(file.absoluteString as NSString, visibility: .all)
        provider.registerObject(file as NSURL, visibility: .all)
        guard case .file(let url) = try await dropped(provider) else { return #expect(Bool(false), "taken for text") }
        #expect(url.isFileURL && url.lastPathComponent == "a book.pdf")
    }

    /// The books that are dragged from the shelves are text, and must still be taken.
    @Test(arguments: [[12], [12, 13]] as [[Int64]]) func booksOfTheShelvesAreBooks(_ ids: [Int64]) async throws {
        guard case .book(let text) = try await dropped(NSItemProvider(object: BookDrag.payload(ids) as NSString)) else {
            return #expect(Bool(false), "taken for a file")
        }
        #expect(BookDrag.ids(in: [text]) == ids)
    }
}
