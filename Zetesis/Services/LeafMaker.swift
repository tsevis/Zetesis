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

/// Draws pages of a PDF away from the main thread, a few at a time: the pointer turns them faster than one
/// after the other can be drawn.
enum LeafMaker {
    /// Longest side of a page, in pixels: an open book on a Retina screen.
    private static let side = 800
    private static let lanes = 4

    private struct Drawn: Sendable {
        let place: Int
        let image: CGImage?
    }

    /// `pages` counted from 1; nil for pages spread over the whole book after its cover. In order, blank pages passed over.
    static func leaves(of pdf: URL, pages: [Int]?) -> AsyncStream<Leaf> {
        AsyncStream { stream in
            let work = Task.detached(priority: .userInitiated) {
                defer { stream.finish() }
                guard let document = PDFDocument(url: pdf), !document.isLocked else { return }
                let count = document.pageCount
                let wanted = pages?.map { $0 - 1 }.filter { (0..<count).contains($0) } ?? (count > 2 ? LeafPlan.spread(count - 1).map { $0 + 1 } : LeafPlan.spread(count))
                await draw(wanted, of: pdf) { stream.yield($0) }
            }
            stream.onTermination = { _ in work.cancel() }
        }
    }

    /// Every lane has a program of its own that draws (PageArtist).
    private static func draw(_ wanted: [Int], of pdf: URL, yield: (Leaf) -> Void) async {
        let (drawn, output) = AsyncStream.makeStream(of: Drawn.self)
        let work = Task.detached(priority: .userInitiated) {
            await withTaskGroup(of: Void.self) { group in
                for lane in 0..<min(lanes, wanted.count) {
                    group.addTask {
                        var places = Array(Swift.stride(from: lane, to: wanted.count, by: lanes))[...]
                        try? PageArtist.standard.pages(places.map { wanted[$0] + 1 }, of: pdf, side: side, .userInitiated) { page in
                            guard let place = places.popFirst() else { return }
                            output.yield(Drawn(place: place, image: page.flatMap(picture)))
                        }
                        // A page that was too much for it took the rest of the lane along: the others are shown without them.
                        for place in places { output.yield(Drawn(place: place, image: nil)) }
                    }
                }
            }
            output.finish()
        }
        await withTaskCancellationHandler {
            var waiting: [Int: CGImage?] = [:], next = 0, made = 0
            for await page in drawn {
                waiting[page.place] = .some(page.image)
                while let image = waiting.removeValue(forKey: next) {
                    if let image {
                        yield(Leaf(id: made, page: wanted[next] + 1, rowid: nil, content: .picture(image)))
                        made += 1
                    }
                    next += 1
                }
            }
        } onCancel: { work.cancel() }
    }

    /// Nil for a blank page.
    private static func picture(_ page: DrawnPage) -> CGImage? {
        guard let image = page.image, PageDrawing.analysis(of: image)?.isBlank != true else { return nil }
        return image
    }
}
