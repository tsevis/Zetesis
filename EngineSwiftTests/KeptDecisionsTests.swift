import XCTest

/// What a person decided about a book, and what was read of it, stay with the book: when its file goes elsewhere, when a
/// list of the engine is damaged, and when the file is corrected.
final class KeptDecisionsTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws {
        engines = try TwoEngines()
        try engines.useStandInTools()
        try engines.put("Art/Tesserae.txt", "a book about glass and gold")
        try engines.put("Art/Other.txt", "a book about something else")
        try update()
    }
    override func tearDown() { engines.remove() }

    @discardableResult
    private func update(line: UInt = #line) throws -> String {
        let (status, said) = try engines.runProgram(["update", "--now"])
        XCTAssertEqual(status, 0, line: line)
        return said
    }

    private func setTopic(_ topic: String, of key: String) throws {
        try SetTopic.run(Data(#"[{"key": "\#(key)", "topic": "\#(topic)", "auto": false}]"#.utf8), home: engines.swiftHome())
    }

    private func move(_ from: String, to: String) throws {
        let to = engines.library.appending(path: to)
        try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: engines.library.appending(path: from), to: to)
    }

    /// The topic of a book, when a person gave it.
    private func handTopic(of key: String) throws -> String? {
        try Topics(home: engines.swiftHome())[ExactText(key)].flatMap { $0.isAutomatic ? nil : $0.topic.string }
    }

    private func text(of key: String) throws -> String {
        try String(contentsOf: engines.data("swift").appending(path: "text/\(TwoEngines.cacheName(key)).jsonl"), encoding: .utf8)
    }

    // MARK: What the app keeps

    /// The trays and the languages a person chose are the app's: it asks where their books went.
    func testTheAppIsToldWhereABookWent() throws {
        try engines.put("Art/Twin.txt", "a book with a copy")
        try engines.put("Art/Unclear.txt", "a book that may be either")
        try update()
        try move("Art/Tesserae.txt", to: "Elsewhere/Glass and Gold.txt")
        try move("Art/Twin.txt", to: "Elsewhere/Twin.txt")
        try engines.put("Art/A copy.txt", "a book with a copy")
        try move("Art/Unclear.txt", to: "Elsewhere/One.txt")
        try engines.put("Elsewhere/Two.txt", "a book that may be either")
        try update()
        let asked = ["Art/Tesserae", "Art/Twin", "Art/Unclear", "Art/Other", "Art/Never there"]
        XCTAssertEqual(try MovedBooks.places(of: asked, home: engines.swiftHome()), ["Art/Tesserae": "Elsewhere/Glass and Gold", "Art/Twin": "Elsewhere/Twin"])
    }

    // MARK: Topics

    func testATopicSetByHandFollowsItsFile() throws {
        try setTopic("Mosaics", of: "Art/Tesserae")
        try update()
        try move("Art/Tesserae.txt", to: "Elsewhere/Glass and Gold.txt")
        try engines.put("Elsewhere/Stranger.txt", "a book nobody has seen")
        try update()
        XCTAssertEqual(try handTopic(of: "Elsewhere/Glass and Gold"), "Mosaics")
        XCTAssertNil(try handTopic(of: "Elsewhere/Stranger"))
    }

    /// The Finder moves a file to another disk by copying it: an update may find both, and guess a topic for the new one.
    func testATopicSetByHandFollowsAFileThatIsCopiedAndThenDeleted() throws {
        try setTopic("Mosaics", of: "Art/Tesserae")
        try update()
        try engines.put("Elsewhere/Tesserae.txt", "a book about glass and gold")
        try update()
        XCTAssertNil(try handTopic(of: "Elsewhere/Tesserae"))
        try FileManager.default.removeItem(at: engines.library.appending(path: "Art/Tesserae.txt"))
        try update()
        XCTAssertEqual(try handTopic(of: "Elsewhere/Tesserae"), "Mosaics")
    }

    func testAFileThatComesBackHasTheTopicItWasGivenLast() throws {
        try setTopic("Mosaics", of: "Art/Tesserae")
        try update()
        try move("Art/Tesserae.txt", to: "Elsewhere/Glass.txt")
        try update()
        try setTopic("Glass", of: "Elsewhere/Glass")
        try update()
        try move("Elsewhere/Glass.txt", to: "Third/Glass.txt")
        try update()
        XCTAssertEqual(try handTopic(of: "Third/Glass"), "Glass")
        try setTopic("Gold", of: "Third/Glass")
        try move("Third/Glass.txt", to: "Art/Tesserae.txt")
        try update()
        XCTAssertEqual(try handTopic(of: "Art/Tesserae"), "Gold")
    }

    /// A copy put aside is a book of its own again once it is back, and the person may have given the two other topics.
    func testACopyThatWasBackKeepsItsOwnTopicWhenTheOtherGoes() throws {
        try setTopic("Mosaics", of: "Art/Tesserae")
        try update()
        try move("Art/Tesserae.txt", to: "Elsewhere/Glass.txt")
        try update()
        try engines.put("Art/Tesserae.txt", "a book about glass and gold")
        try update()
        try setTopic("Gold", of: "Elsewhere/Glass")
        try update()
        try FileManager.default.removeItem(at: engines.library.appending(path: "Elsewhere/Glass.txt"))
        try update()
        XCTAssertEqual(try handTopic(of: "Art/Tesserae"), "Mosaics")
    }

    /// The topics of a safety copy from before the move name the book by its old place.
    func testGoingBackToAnEarlierCopyFindsTheBookWhereItIsNow() throws {
        try setTopic("Mosaics", of: "Art/Tesserae")
        try update()
        let copies = SafetyCopies(home: try engines.swiftHome())
        try copies.keep(choices: Data())
        try move("Art/Tesserae.txt", to: "Elsewhere/Glass.txt")
        try update()
        _ = try copies.goBack(.init(name: copies.list()[0].name, choices: Data()))
        XCTAssertNil(try handTopic(of: "Elsewhere/Glass"))
        try update()
        XCTAssertEqual(try handTopic(of: "Elsewhere/Glass"), "Mosaics")
    }

    /// A converter puts the same page of its own in many folders: it does not say which book one is.
    func testAPageThatManyBooksShareDoesNotHandATopicOver() throws {
        for (name, own) in [("Alpha", "a book about looms"), ("Beta", "a book about boats")] {
            try engines.put("Art/\(name).txt", own)
            try engines.put("Art/\(name)/about.md", "made by the converter")
        }
        try setTopic("Weaving", of: "Art/Alpha")
        try update()
        for gone in ["Art/Alpha.txt", "Art/Alpha"] { try FileManager.default.removeItem(at: engines.library.appending(path: gone)) }
        try update()
        XCTAssertNil(try handTopic(of: "Art/Beta"))
    }

    /// The engine's folder may be on a disk that others write to: a link there must not lead it to delete elsewhere.
    func testALinkInPlaceOfTheMarksIsNotFollowed() throws {
        let marks = URL(filePath: try engines.swiftHome().marksFolder.text), outside = engines.folder.appending(path: "Documents")
        let theirs = outside.appending(path: "letter.txt"), fm = FileManager.default
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("dear".utf8).write(to: theirs)
        try fm.removeItem(at: marks)
        try fm.createSymbolicLink(at: marks, withDestinationURL: outside)
        XCTAssertNotEqual(try engines.runProgram(["update", "--now"]).status, 0)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: outside.path), ["letter.txt"])
    }

    // MARK: A closed folder

    /// The books of a folder that cannot be read stay, also when the list of what it held is cut short.
    func testAClosedFolderKeepsItsBooksWhenTheListOfFoldersIsCutShort() throws {
        try engines.put("Art/Deep/Kosmos.txt", "a book further in")
        try engines.put("Open.txt", "a book at the top")
        try update()
        let folder = engines.library.appending(path: "Art").path, fm = FileManager.default
        try Data(#"{"": {"d": ["A"#.utf8).write(to: engines.data("swift").appending(path: "dirs.json"))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: folder)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        try update()
        let keys = try JSONReader.read(engines.swiftHome().inventory.contents()).array?.map { $0.object?["key"]?.string }
        XCTAssertEqual(keys, ["Art/Deep/Kosmos", "Art/Other", "Art/Tesserae", "Open"])
        XCTAssertTrue(try text(of: "Art/Deep/Kosmos").contains("further in"))
    }

    // MARK: A corrected file

    func testAFileOfTheSameSizeThatHoldsSomethingElseIsReadAgain() throws {
        try engines.put("Art/Tesserae.txt", "a book about glass and lead")
        try update()
        XCTAssertTrue(try text(of: "Art/Tesserae").contains("lead"))
    }

    /// A library copied to another disk may have new dates: reading it all again would take days of recognition.
    func testAFileWithAnotherDateAndNothingElseIsNotReadAgain() throws {
        let file = engines.library.appending(path: "Art/Tesserae.txt").path
        for date in [Date(timeIntervalSince1970: 1_000_000_000), Date(timeIntervalSince1970: 1_100_000_000)] {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file)
            XCTAssertFalse(try update().contains("text: book"))
        }
        try engines.put("Art/Tesserae.txt", "a book about glass and lead")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_200_000_000)], ofItemAtPath: file)
        XCTAssertTrue(try update().contains("text: book"))
    }

    /// An update that ends before it has read the corrected file leaves it for the next one.
    func testACorrectedFileIsReadAgainAlsoWhenItCouldNotBeReadAtFirst() throws {
        let home = try engines.swiftHome()
        try engines.put("Art/Tesserae.txt", "a book about glass and lead")
        try BookMarks.look(at: "Art/Tesserae", files: ["Art/Tesserae.txt"], home: home, present: [])
        try update()
        XCTAssertTrue(try text(of: "Art/Tesserae").contains("lead"))
    }

    /// A note's other colour may leave the file at the size it had: its text is what it was.
    func testNotesThatLeaveTheSizeAsItWasDoNotMakeTheBookBeReadAgain() throws {
        try engines.put("Art/Tesserae.txt", "a book about glass and lead")
        try Noted.run(Data(#"[{"key": "Art/Tesserae", "before": 27}]"#.utf8), home: engines.swiftHome())
        XCTAssertFalse(try update().contains("text: book"))
        XCTAssertTrue(try text(of: "Art/Tesserae").contains("gold"))
    }
}
