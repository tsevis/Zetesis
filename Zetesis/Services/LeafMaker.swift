import CoreGraphics
import PDFKit

/// A page of a book being leafed through.
struct Leaf: Identifiable, Sendable {
    enum Content: Sendable {
        case picture(CGImage)
        /// The indexed text, for a book without a PDF.
        case text(String)
    }

    /// Its place among the pages shown.
    let id: Int
    let page: Int
    /// The page's row in the index, where the reader needs it.
    let rowid: Int64?
    let content: Content
}

/// Draws pages of a PDF away from the main thread, one at a time, so the first is seen at once.
enum LeafMaker {
    /// `pages` counted from 1; nil for pages spread over the whole book. Blank pages are passed over.
    static func leaves(of pdf: URL, pages: [Int]?) -> AsyncStream<Leaf> {
        AsyncStream { stream in
            let work = Task.detached(priority: .userInitiated) {
                defer { stream.finish() }
                guard let document = PDFDocument(url: pdf), !document.isLocked else { return }
                let wanted = pages?.map { $0 - 1 }.filter { (0..<document.pageCount).contains($0) }
                    ?? LeafPlan.spread(document.pageCount)
                var made = 0
                for index in wanted {
                    guard !Task.isCancelled else { return }
                    let image = autoreleasepool { document.page(at: index).flatMap { CoverMaker.picture(of: $0) } }
                    guard let image, CoverMaker.analysis(of: image)?.isBlank != true else { continue }
                    stream.yield(Leaf(id: made, page: index + 1, rowid: nil, content: .picture(image)))
                    made += 1
                }
            }
            stream.onTermination = { _ in work.cancel() }
        }
    }
}
