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

    /// The first drag opens the book whichever way it goes, and going back never runs past the cover.
    @Test func pagesTurnWithTheDragAndBackAgain() {
        #expect(LeafPlan.forward(-5, turned: 0, before: 1) == -1)
        #expect(LeafPlan.forward(5, turned: 0, before: -1) == 1)
        #expect(LeafPlan.forward(5, turned: 3, before: -1) == -1)
        #expect(LeafPlan.turned(from: 2, by: 1.5 * LeafPlan.stride) == 3.5)
        #expect(LeafPlan.turned(from: 2, by: -900) == 0)
        #expect(LeafPlan.turned(from: 2, by: 9000) == Double(LeafPlan.limit - 1))
    }

    @Test func onlyTheTopPageIsOnItsWay() {
        #expect((0..<4).map { LeafPlan.lift(of: $0, turned: 1.5) } == [1, 0.5, 0, 0])
    }

    /// The card never covers the book it belongs to, and never leaves the window.
    @Test(arguments: [CGRect(x: 100, y: 200, width: 20, height: 150), CGRect(x: 960, y: 560, width: 20, height: 130),
                      CGRect(x: 10, y: 0, width: 20, height: 100), CGRect(x: 0, y: 20, width: 1000, height: 60),
                      CGRect(x: 0, y: 600, width: 1000, height: 60)])
    func theCardStandsBesideItsBook(book: CGRect) {
        let area = CGSize(width: 1000, height: 700), card = LeafPlan.card(CGSize(width: 372, height: 576), in: CGSize(width: 1000, height: 700))
        let frame = CGRect(origin: LeafPlan.origin(of: card, beside: book, in: area), size: card)
        #expect(CGRect(origin: .zero, size: area).contains(frame))
        #expect(!frame.intersects(book))
    }
}
