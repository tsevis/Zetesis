import CoreGraphics
import Testing
@testable import Zetesis

@Suite struct SpreadTests {
    @Test("Facing pages: the cover stands alone and the last page may too")
    func facingPages() {
        #expect(Spread.pages(at: 1, of: 10, layout: .two) == 1...1)
        #expect(Spread.pages(at: 2, of: 10, layout: .two) == 2...3)
        #expect(Spread.pages(at: 3, of: 10, layout: .two) == 2...3)
        #expect(Spread.pages(at: 10, of: 10, layout: .two) == 10...10)
        #expect(Spread.pages(at: 7, of: 10, layout: .one) == 7...7)
    }

    @Test("A step turns the whole spread and stops at the ends of the book")
    func steps() {
        #expect(Spread.step(from: 1, by: 1, of: 10, layout: .two) == 2)
        #expect(Spread.step(from: 3, by: 1, of: 10, layout: .two) == 4)
        #expect(Spread.step(from: 4, by: -1, of: 10, layout: .two) == 2)
        #expect(Spread.step(from: 2, by: -1, of: 10, layout: .two) == 1)
        #expect(Spread.step(from: 10, by: 1, of: 10, layout: .two) == 10)
        #expect(Spread.step(from: 9, by: 1, of: 9, layout: .two) == 8)
        #expect(Spread.step(from: 1, by: -1, of: 10, layout: .one) == 1)
        #expect(Spread.step(from: 10, by: 1, of: 10, layout: .one) == 10)
    }
}

@Suite struct MenuPlaceTests {
    @Test("A card asked for at the room's far corner still stands whole inside it")
    func staysInside() {
        let card = CGSize(width: 300, height: 340), room = CGSize(width: 1000, height: 700)
        let far = MenuPlace.middle(of: card, at: CGPoint(x: 995, y: 690), in: room)
        #expect(far.x + card.width / 2 <= room.width - 12)
        #expect(far.y + card.height / 2 <= room.height - 12)
        let near = MenuPlace.middle(of: card, at: CGPoint(x: 200, y: 100), in: room)
        #expect(near.x - card.width / 2 == 212)
        #expect(near.y - card.height / 2 == 112)
    }
}
