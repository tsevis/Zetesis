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
        #expect(LeafPlan.turned(from: 2, by: 9000) == Double(LeafPlan.limit) / 2)
    }

    /// The arrows turn whole sheets, also from a sheet let go halfway, and stop at the cover and at the end.
    @Test func anArrowTurnsOneSheet() {
        #expect(LeafPlan.turned(from: 0, sheets: 1) == 1)
        #expect(LeafPlan.turned(from: 2.4, sheets: 1) == 3)
        #expect(LeafPlan.turned(from: 0, sheets: -1) == 0)
        #expect(LeafPlan.turned(from: Double(LeafPlan.limit) / 2, sheets: 1) == Double(LeafPlan.limit) / 2)
    }

    /// Every page is met once, in order, and the last sheet turns only when nothing more is coming.
    @Test func sheetsCarryThePagesInOrder() {
        #expect((0..<3).flatMap { [LeafPlan.back(of: $0), LeafPlan.front(of: $0 + 1)] } == Array(0..<6))
        #expect(LeafPlan.sheets(3, isWhole: false) == 1)
        #expect(LeafPlan.sheets(3, isWhole: true) == 2)
        #expect(LeafPlan.sheets(0, isWhole: true) == 0)
    }

    /// The open book stands on its ledge, is never smaller than on the shelf, and both its pages are in the window.
    @Test(arguments: [CGRect(x: 100, y: 70, width: 20, height: 144), CGRect(x: 960, y: 420, width: 20, height: 144),
                      CGRect(x: 300, y: 300, width: 180, height: 250)])
    func theBookOpensWhereItStands(book: CGRect) {
        let area = CGSize(width: 1000, height: 700)
        let stand = LeafPlan.stand(book, aspect: 0.72, isOnLedge: true, in: area)
        #expect(stand.top >= 0 && stand.page.height >= book.height)
        #expect(abs(stand.top + stand.page.height - book.maxY) < 0.001)
        #expect(stand.openFold - stand.page.width >= 0 && stand.openFold + stand.page.width <= area.width)
        #expect(stand.closedFold == min(book.minX, area.width - 6 - stand.page.width))
    }
}
