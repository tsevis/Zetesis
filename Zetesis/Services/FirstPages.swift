import CoreGraphics
import Foundation
import os

/// Makes the first pages of papers and keeps them, one at a time: the room may ask for several at once, and the library's
/// disk serves the engine too.
actor FirstPages {
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "covers")

    func picture(_ key: String, page: Int, of pdf: URL, _ store: CoverStore) -> CGImage? {
        // It was scrolled past while it waited.
        guard !Task.isCancelled else { return nil }
        if let kept = store.picture(for: key, side: CoverMaker.side) { return kept }
        guard (try? pdf.checkResourceIsReachable()) == true,
              let data = autoreleasepool(invoking: { CoverMaker.page(page, of: pdf) }) else { return nil }
        do { try store.keep(data, for: key) } catch {
            Self.log.error("first page not kept: \(error.localizedDescription)")
        }
        return store.picture(for: key, side: CoverMaker.side)
    }
}
