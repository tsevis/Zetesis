import CoreGraphics
import Testing

struct LeafPlanTests {
    @Test func aLongBookIsSampledFromCoverToEnd() {
        let pages = LeafPlan.spread(300)
        #expect(pages.count == LeafPlan.limit)
        #expect(pages.first == 0 && pages.last == 299)
        #expect(Set(pages).count == pages.count)
        #expect(LeafPlan.spread(3) == [0, 1, 2])
        #expect(LeafPlan.spread(0).isEmpty)
    }

    @Test func thePointerReachesTheFirstAndTheLastPage() {
        #expect(LeafPlan.leaf(at: -0.1, of: 5) == 0)
        #expect(LeafPlan.leaf(at: 0.5, of: 5) == 2)
        #expect(LeafPlan.leaf(at: 1, of: 5) == 4)
        #expect(LeafPlan.leaf(at: 0.5, of: 0) == 0)
    }

    /// The card never covers the book it belongs to, and never leaves the window.
    @Test(arguments: [CGRect(x: 100, y: 200, width: 20, height: 150), CGRect(x: 960, y: 560, width: 20, height: 130),
                      CGRect(x: 10, y: 0, width: 20, height: 100), CGRect(x: 0, y: 20, width: 1000, height: 60),
                      CGRect(x: 0, y: 600, width: 1000, height: 60)])
    func theCardStandsBesideItsBook(book: CGRect) {
        let area = CGSize(width: 1000, height: 700), card = CGSize(width: 252, height: 396)
        let frame = CGRect(origin: LeafPlan.origin(of: card, beside: book, in: area), size: card)
        #expect(CGRect(origin: .zero, size: area).contains(frame))
        #expect(!frame.intersects(book))
    }
}
