import CoreGraphics
import Testing

struct LibraryHallTests {
    private func topic(_ name: String, _ count: Int, from first: Int64) -> LibraryHall.Topic {
        .init(name: name, volumes: (0..<Int64(count)).map { .init(id: first + $0, width: 1.2 + Double($0 % 5), height: 18 + Double($0 % 12)) })
    }

    private var topics: [LibraryHall.Topic] {
        [topic("Large", 1400, from: 0), topic("Middle", 290, from: 2000), topic("Small", 9, from: 3000), topic("One", 1, from: 4000), topic("New", 0, from: 5000)]
    }

    /// Catches a book that is lost, drawn twice, or that hangs in the air or goes through an upright of the photograph.
    @Test(arguments: [CGSize(width: 1500, height: 800), CGSize(width: 420, height: 900), CGSize(width: 3000, height: 700)])
    func everyBookStandsOnceOnABoard(window: CGSize) {
        let hall = LibraryHall(topics, in: window)
        for topic in topics {
            let bays = hall.runs.filter { $0.topic == topic.name }.flatMap(\.bays)
            #expect(!bays.isEmpty)
            #expect(bays.flatMap(\.books).map(\.id) == topic.volumes.map(\.id))
        }
        for bay in hall.bays {
            let boards = (0..<HallPlan.shelves).map { bay.frame.maxY - HallPlan.shelf - Double($0) * HallPlan.step }
            for book in bay.books {
                #expect(boards.contains { abs($0 - book.frame.maxY) < 0.001 })
                #expect(book.frame.minX >= bay.frame.minX + HallPlan.post && book.frame.maxX <= bay.frame.maxX - HallPlan.post)
            }
        }
    }

    /// Catches two topics in one bay, where a click would open the wrong one.
    @Test func noBayIsTakenTwice() {
        let bays = LibraryHall(topics, in: CGSize(width: 1500, height: 800)).bays.map { [$0.column, $0.row] }
        #expect(!bays.isEmpty && Set(bays).count == bays.count)
    }

    /// Catches a wall that is one endless row: seen whole, its books would be too small to tell.
    @Test func theWallHasTheShapeOfTheWindow() {
        let wide = LibraryHall(topics, in: CGSize(width: 2400, height: 700)).bounds, tall = LibraryHall(topics, in: CGSize(width: 700, height: 1400)).bounds
        #expect(wide.width > wide.height && tall.width < tall.height)
    }

    /// Catches a zoom that slides the wall away from under the pointer, also when it stops at the nearest or farthest.
    @Test(arguments: [1.4, 0.7, 100, 0.001])
    func zoomKeepsWhatIsUnderThePointer(factor: Double) {
        let camera = HallCamera(middle: CGPoint(x: 320, y: 150), scale: 1.3), size = CGSize(width: 900, height: 600), pointer = CGPoint(x: 700, y: 80)
        let place = camera.place(under: pointer, in: size), now = camera.zoomed(by: factor, about: pointer, in: size)
        #expect(HallCamera.scales.contains(now.scale) && now.scale != camera.scale)
        #expect(abs(now.seen(place, in: size).x - pointer.x) < 0.001 && abs(now.seen(place, in: size).y - pointer.y) < 0.001)
    }

    /// Catches a view of the whole that leaves a part of it out of the window.
    @Test func framingShowsAllOfAPart() {
        let part = CGRect(x: 200, y: 540, width: 700, height: 270), size = CGSize(width: 960, height: 520)
        let seen = HallCamera.framing(part, in: size).seen(part, in: size)
        #expect(CGRect(origin: .zero, size: size).contains(seen) && seen.width > size.width * 0.7)
    }

    /// Catches the + key going nearer to an empty shelf while the books are left out of sight.
    @Test func thePlusKeyFindsTheNearestBook() throws {
        let volumes = { (from: Int64) in (from..<from + 3).map { LibraryHall.Volume(id: $0, width: 3, height: 24) } }
        let hall = LibraryHall([.init(name: "Lace", volumes: volumes(1)), .init(name: "Mosaics", volumes: volumes(11))], in: CGSize(width: 1000, height: 600))
        let last = try #require(hall.bays.last)
        let found = try #require(hall.books(nearest: CGPoint(x: last.frame.midX, y: last.frame.maxY)))
        #expect(last.books.contains { $0.frame.contains(found) })
        #expect(LibraryHall([], in: CGSize(width: 1000, height: 600)).books(nearest: .zero) == nil)
    }
}
