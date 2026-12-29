import XCTest

final class ShelfTests: XCTestCase {
    private func book(_ id: Int64, pages: Int = 260) -> Book {
        Book(id: id, key: "\(id)", title: "Book \(id)", author: "", topic: "t", tags: [], autoTopic: false,
             files: [], markdown: [], folder: nil, images: 0, pages: pages, added: .distantPast)
    }

    private func items(_ ids: ClosedRange<Int64>, width: Double) -> [ShelfItem] {
        ids.map { ShelfItem(id: $0, pose: .spine, standing: .idle, width: width, height: 100) }
    }

    /// In the first drawings a topic's name stood at the end of a shelf, cut off, with its books below.
    func testATopicsNameStandsWithItsFirstBook() {
        let layout = ShelfLayout(spineGap: 0, coverGap: 0, sectionGap: 20, isJustified: false)
        let rows = layout.rows([.init(name: nil, items: items(1...8, width: 10)), .init(name: "Lace", items: items(9...10, width: 10))],
                               width: 130) { _ in 25 }
        XCTAssertEqual(rows.map { $0.slots.map(\.item.id) }, [Array(1...8), [9, 10]])
        XCTAssertEqual(rows.map { $0.labels.map(\.text) }, [[], ["Lace"]])
    }

    func testBooksStayInsideTheShelfAndFullShelvesReachItsEnd() {
        let layout = ShelfLayout(spineGap: 20, coverGap: 20, sectionGap: 20, isJustified: true)
        let rows = layout.rows([.init(name: nil, items: items(1...5, width: 30))], width: 145) { _ in 0 }
        XCTAssertEqual(rows.map { $0.slots.map(\.x) }, [[0, 57.5, 115], [0, 50]])
    }

    /// A book found by clicking is the one drawn there.
    func testABookIsFoundWhereItStands() {
        let row = ShelfRow(id: 0, slots: [.init(item: items(1...1, width: 10)[0], x: 0), .init(item: items(2...2, width: 10)[0], x: 14)], labels: [])
        XCTAssertEqual([5, 12, 14, 24].map { row.item(at: $0)?.id }, [1, nil, 2, nil])
    }

    /// A drag from the shelves carries the whole selection as one text.
    func testSeveralBooksAreDraggedTogether() {
        XCTAssertEqual(BookDrag.ids(in: [BookDrag.payload([3, 5])]), [3, 5])
    }

    func testASearchTurnsTheBooksWithMostMatchesAndClosesUpTheRest() {
        let books = (1...300).map { book($0) }
        let found = Dictionary(uniqueKeysWithValues: (1...40).map { (Int64($0), $0) })
        let items = ShelfPlan(zoom: ShelfZoom(value: 0.5), found: found)
            .sections([(nil, books)]) { .cloth(seed: $0.id) }[0].items
        XCTAssertEqual(items.filter { $0.pose == .cover }.map(\.id), Array(17...40))
        XCTAssertEqual(items[0].standing, .match(pages: 1))
        XCTAssertGreaterThan(items[0].width, ShelfPlan.closedUp)
        XCTAssertEqual(items[299].width, ShelfPlan.closedUp)
    }

    // MARK: - Covers

    private func page(_ colour: (Int, Int) -> RGB) -> CoverAnalysis {
        CoverAnalysis(pixels: (0..<CoverAnalysis.side * CoverAnalysis.side).map { colour($0 % CoverAnalysis.side, $0 / CoverAnalysis.side) })
    }

    private let white = RGB(r: 0.97, g: 0.97, b: 0.96), ink = RGB(r: 0.1, g: 0.1, b: 0.1), red = RGB(r: 0.8, g: 0.1, b: 0.1)

    /// A page of text is no cover, but a white cover with a red mark on it is.
    func testATextPageIsNotACover() {
        let text = page { x, y in y % 4 == 0 && x % 3 != 0 && (8..<56).contains(x) ? ink : white }
        let cover = page { x, y in (24..<40).contains(x) && (24..<40).contains(y) ? red : white }
        let blackCover = page { x, y in (20..<30).contains(y) ? white : ink }
        XCTAssertTrue(text.isPaper)
        XCTAssertFalse(blackCover.isPaper)
        XCTAssertFalse(cover.isPaper)
        XCTAssertEqual(cover.spine.r, red.r, accuracy: 0.001)
        XCTAssertEqual(cover.spine.g, red.g, accuracy: 0.001)
    }

    /// Titles were stamped over covers that already had theirs, dark on dark.
    func testOnlyABareBindingGetsItsTitleStamped() {
        let cloth = page { x, _ in RGB(r: 0.3 + Double(x) * 0.001, g: 0.1, b: 0.1) }
        let lettered = page { x, y in (20..<40).contains(y) && x % 4 < 2 ? RGB(r: 0.8, g: 0.6, b: 0.3) : RGB(r: 0.2, g: 0.2, b: 0.2) }
        XCTAssertTrue(cloth.isBareBinding)
        XCTAssertFalse(lettered.isBareBinding)
    }

    func testCodesAreToldFromTitles() {
        XCTAssertEqual(["decoratorsassist01lond", "gre_cd1", "isbn_9781497200012"].map(ShelfLabel.isCode), [true, true, true])
        XCTAssertEqual(["larivista-1925-vol2", "scarves", "1000 tiles", "装饰的法则02"].map(ShelfLabel.isCode), [false, false, false, false])
        XCTAssertEqual(ShelfLabel.short("[Old lace : a handbook"), "Old lace")
        XCTAssertEqual(ShelfLabel.short("larivista-1925-vol2"), "larivista 1925 vol2")
    }

    /// The panel of a book read "A quilters album  4050 pieced blocks", and "Unknown" stood as its author.
    func testNamesTakenFromFilesAreReadAsNames() {
        XCTAssertEqual(["Tile art  a history of tiles", "Ornament  The Politics of Architecture", "Mix  Match Recipes", "Lace  ", "The 1718 coverlet  69 blocks  a guide"]
            .map(BookNames.title), ["Tile art: a history of tiles", "Ornament: The Politics of Architecture", "Mix  Match Recipes", "Lace", "The 1718 coverlet: 69 blocks  a guide"])
        XCTAssertEqual(["Author Unknown", "etc.", "z-library.sk, 1lib.sk, z-lib.sk", "Day, Lewis Foreman", "Unknown Fields Division", "swift.org"]
            .map(BookNames.author), ["", "", "", "Day, Lewis Foreman", "Unknown Fields Division", "swift.org"])
    }
}
