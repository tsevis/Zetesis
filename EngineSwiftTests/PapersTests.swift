import XCTest

final class PapersTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
    }
    override func tearDown() { engines.remove() }

    private func put(_ name: String, _ title: String, _ author: String, cites: String, last: String = "") throws {
        let front = """
            COMPUTER GRAPHICS Proceedings, Annual Conference Series, 2001

            \(title)
            \(author)
            University of Toronto

            Abstract
            This paper is about \(title.lowercased()), and the way it is done.
            """
        let list = """
            REFERENCES
            [1] Hausner, A. \(cites). In Proceedings of ACM SIGGRAPH 2001, 573-580.
            [2] P. Haeberli. Paint by numbers: Abstract image represen-
            tations. Computer Graphics, 24(4), 1990.
            [3] SAITO T., TAKAHASHI T.: Comprehensible rendering of shapes. Computer Graphics 24, 4 (1990), 197–206.
            \(last)
            """
        try engines.put(name + ".pdf", "\(front)\u{C}\(list)\u{C}")
    }

    /// Which items are papers, what each is called and which cites which: any of it wrong is wrong in the app's Study.
    func testThePapersAreThoseThatPythonFinds() throws {
        let hausner = "Simulating Decorative Mosaics", again = "Simulating Decora-\ntive Mosaics"
        try put("Hausner2001_Simulating_Mosaics", hausner, "Alejo Hausner", cites: "Another Work Altogether Here")
        try put("Later2003", "Rendering Traditional Mosaics Again", "Gershon Elber1, George Wolberg2", cites: again)
        try put("2103.01234v2", "ON DECORATIVE MOSAICS OF THE GREEKS\nAND THEIR TESSERAE", "MARIA PAPPA AND J. DOE", cites: again)
        try put("paper_x", "Surface Mosaics", "Yu-Kun Lai", cites: again, last: "[4] Elber, G. Rendering traditional mosaics again. The Visual Computer, 2003.")
        try put("paper_y", "Μωσαϊκά της Ύστερης Αρχαιότητας", "Νίκος Παππάς", cites: again, last: "[4] Y. Lai. Surface Mosaics. 2006.")
        try engines.put("A Real Book (A. Writer).pdf", "Mosaics. ISBN 0-500-00000-0. University Press\u{C}Bibliography\nMany books.\u{C}")
        try engines.put("cover.pdf", "ResearchGate\nSee discussions, stats, and author profiles for this publication\u{C}Abstract\nWe say what a cover is, at some length, for all to read.\u{C}")
        try engines.indexLibrary()
        try engines.python(["-c", "import papers; assert papers.main()"])
        let papers = Papers(home: try engines.swiftHome())
        XCTAssertTrue(try papers.make())
        let theirs = try engines.made("papers.json", by: "python")
        XCTAssertEqual(try engines.made("papers.json", by: "swift"), theirs)
        XCTAssertTrue(theirs.contains("Paint by numbers") && theirs.contains("\"cites\": [") && theirs.contains("On Decorative Mosaics of the Greeks"), theirs)
        XCTAssertFalse(try papers.make(), "made again though nothing changed")
    }
}
