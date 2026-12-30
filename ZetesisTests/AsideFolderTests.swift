import Foundation
import Testing

/// The copies that were not kept go to `_Duplicates` and can come back: a wrong path here moves a person's books.
@Suite struct AsideFolderTests {
    private func book(_ id: Int64, _ key: String, files: [String], markdown: [String] = [], folder: String? = nil) -> Book {
        Book(id: id, key: key, title: key, author: "", topic: "", tags: [], autoTopic: false, files: files,
             markdown: markdown, folder: folder, images: 0, pages: 10, added: .distantPast)
    }

    /// A copy in a folder that was added to the library stays on that folder's disk, where the engine does not read it.
    @Test func aCopyGoesToTheDuplicatesOfTheFolderItIsIn() {
        #expect(AsideFolder.path(of: "Art/One.pdf", folders: ["Papers"]) == "_Duplicates/Art/One.pdf")
        #expect(AsideFolder.path(of: "Papers/Deep/Three.epub", folders: ["Papers"]) == "Papers/_Duplicates/Deep/Three.epub")
        #expect(AsideFolder.path(of: "Papers", folders: ["Papers"]) == nil)
        // A folder of that name that was added to the library is the person's: nothing is moved into it.
        #expect(AsideFolder.path(of: "Art/One.pdf", folders: ["_Duplicates"]) == nil)
    }

    /// The Markdown folder beside a book is the book too: left behind, the engine would read it as a book of its own.
    @Test func aCopyTakesItsOwnMarkdownFolderWithIt() {
        let copy = book(1, "Art/One", files: ["Art/One.pdf"], markdown: ["Art/One/One.md"], folder: "Art/One")
        let other = book(2, "Art/Two", files: ["Art/Two.pdf"])
        #expect(AsideFolder.moves(of: copy, among: [copy, other], folders: []) == [
            AsideFolder.Move(from: "Art/One.pdf", to: "_Duplicates/Art/One.pdf"),
            AsideFolder.Move(from: "Art/One", to: "_Duplicates/Art/One"),
        ])
    }

    /// A folder that holds another book must stay, and so must the copy: its Markdown left behind without its
    /// file would be read as one more book, a duplicate again.
    @Test func aCopyWhoseMarkdownCannotGoStaysWhereItIs() {
        let copy = book(1, "Art/One", files: ["Art/One.pdf"], markdown: ["Art/One/One.md"], folder: "Art/One")
        let inside = book(2, "Art/One/Plates", files: ["Art/One/Plates.pdf"])
        #expect(AsideFolder.moves(of: copy, among: [copy, inside], folders: []).isEmpty)
        let shelf = book(3, "Art/Three", files: ["Art/Three.pdf"], markdown: ["Art/notes.md"], folder: "Art")
        #expect(AsideFolder.moves(of: shelf, among: [shelf], folders: []).isEmpty)
    }
}

/// On the disk: nothing is written over, a copy goes and comes back whole, and only what was moved is touched.
@Suite struct AsideMoverTests {
    private typealias Move = AsideFolder.Move
    private typealias Copy = AsideFolder.Copy
    private let root: URL
    private let extra: URL
    private var mover: AsideMover { AsideMover(library: root, folders: ["Papers": extra.path(percentEncoded: false)]) }
    private let one = Copy(key: "Art/One", moves: [Move(from: "Art/One.pdf", to: "_Duplicates/Art/One.pdf"), Move(from: "Art/One", to: "_Duplicates/Art/One")])
    private let three = Copy(key: "Papers/Deep/Three", moves: [Move(from: "Papers/Deep/Three.epub", to: "Papers/_Duplicates/Deep/Three.epub")])

    init() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "zetesis-aside-\(UUID().uuidString)", directoryHint: .isDirectory)
        (root, extra) = (base.appending(path: "Library", directoryHint: .isDirectory), base.appending(path: "More", directoryHint: .isDirectory))
        try make(root, "Art/One.pdf", "Art/One/One.md", "Art/One/plate.jpg", "Art/Two.pdf")
        try make(extra, "Deep/Three.epub")
    }

    private func make(_ folder: URL, _ names: String...) throws {
        for name in names {
            let file = folder.appending(path: name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(name.utf8).write(to: file)
        }
    }

    private func has(_ folder: URL, _ name: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: name).path) }

    @Test func copiesAreMovedAndComeBack() throws {
        #expect(mover.settle([], as: [one, three]) == [one, three])
        #expect(has(root, "_Duplicates/Art/One.pdf") && has(root, "_Duplicates/Art/One/plate.jpg") && has(extra, "_Duplicates/Deep/Three.epub"))
        #expect(!has(root, "Art/One.pdf") && !has(root, "Art/One") && !has(extra, "Deep/Three.epub") && has(root, "Art/Two.pdf"))

        #expect(mover.settle([one, three], as: [three]) == [three])
        #expect(has(root, "Art/One.pdf") && has(root, "Art/One/One.md") && !has(extra, "Deep/Three.epub"))
        #expect(mover.settle([three], as: []).isEmpty)
        // The folder it made is gone with the last copy, so the library looks as it did.
        #expect(has(extra, "Deep/Three.epub") && !has(root, "_Duplicates") && !has(extra, "_Duplicates"))
    }

    /// A file that already stands where a copy would go is someone's book: the copy stays where it is.
    @Test func nothingIsWrittenOver() throws {
        try make(root, "_Duplicates/Art/Two.pdf")
        let taken = Copy(key: "Art/Two", moves: [Move(from: "Art/Two.pdf", to: "_Duplicates/Art/Two.pdf")])
        let gone = Copy(key: "Art/Gone", moves: [Move(from: "Art/Gone.pdf", to: "_Duplicates/Art/Gone.pdf")])
        #expect(mover.settle([], as: [taken, gone, one]) == [one])
        #expect(try String(contentsOf: root.appending(path: "Art/Two.pdf"), encoding: .utf8) == "Art/Two.pdf")
        #expect(try String(contentsOf: root.appending(path: "_Duplicates/Art/Two.pdf"), encoding: .utf8) == "_Duplicates/Art/Two.pdf")
    }

    /// A copy goes whole or not at all: its file in `_Duplicates` and its Markdown on the shelves would be two books.
    @Test func aCopyGoesWholeOrNotAtAll() throws {
        try make(root, "_Duplicates/Art/One/other.md")
        #expect(mover.moveTogether(one.moves).isEmpty)
        #expect(has(root, "Art/One.pdf") && has(root, "Art/One/One.md") && !has(root, "_Duplicates/Art/One.pdf"))
    }

    /// The person filed a new book where the copy was: the copy waits whole, and is still known as moved.
    @Test func aCopyThatCannotComeBackWholeWaits() throws {
        #expect(mover.settle([], as: [one]) == [one])
        try make(root, "Art/One.pdf")
        #expect(mover.settle([one], as: []) == [one])
        #expect(!has(root, "Art/One/One.md") && has(root, "_Duplicates/Art/One/One.md") && has(root, "_Duplicates/Art/One.pdf"))
    }

    /// The person deletes copies in the folder, as they are told they may: what is left of one still comes back.
    @Test func whatIsLeftOfACopyComesBack() throws {
        #expect(mover.settle([], as: [one, three]) == [one, three])
        try FileManager.default.removeItem(at: root.appending(path: "_Duplicates/Art/One"))
        try FileManager.default.removeItem(at: extra.appending(path: "_Duplicates/Deep/Three.epub"))
        #expect(mover.settle([one, three], as: []).isEmpty)
        #expect(has(root, "Art/One.pdf") && !has(root, "Art/One") && !has(extra, "Deep/Three.epub"))
    }

    /// With its disk away a copy only seems deleted: its record is what brings it back when the disk returns.
    @Test func aCopyOnADiskThatIsAwayIsNotForgotten() throws {
        #expect(mover.settle([], as: [one, three]) == [one, three])
        let away = extra.deletingLastPathComponent().appending(path: "Away")
        try FileManager.default.moveItem(at: extra, to: away)
        #expect(mover.settle([one, three], as: [one, three]) == [one, three])
        #expect(mover.settle([one, three], as: []) == [three])
        try FileManager.default.moveItem(at: away, to: extra)
        #expect(mover.settle([three], as: []).isEmpty)
        #expect(has(extra, "Deep/Three.epub"))
    }

    /// A folder taken off the library's list and added again later finds its copies still known.
    @Test func aCopyInAFolderThatWasTakenOffTheListIsNotForgotten() {
        #expect(mover.settle([], as: [one, three]) == [one, three])
        #expect(AsideMover(library: root, folders: [:]).settle([one, three], as: []) == [three])
        #expect(mover.settle([three], as: []).isEmpty)
        #expect(has(extra, "Deep/Three.epub"))
    }

    /// Something took the place of the first file before the last one failed: what could not go back is still known.
    @Test func whatCouldNotGoBackIsRemembered() throws {
        let stuck = Copy(key: "Art/One", moves: [Move(from: "Art/One.pdf", to: "_Duplicates/Art/One.pdf"),
                                                 Move(from: "Art/Two.pdf", to: "Art/One.pdf/Two.pdf"),
                                                 Move(from: "Art/Gone.pdf", to: "_Duplicates/Art/Gone.pdf")])
        #expect(mover.settle([], as: [stuck]) == [stuck])
        #expect(has(root, "_Duplicates/Art/One.pdf"))
    }

    /// The others go because this one stays: when it is gone, or is a link to one of them, nothing of the book is left.
    @Test func onlyAFileThatStandsInItsPlaceIsKeptForTheOthers() throws {
        try FileManager.default.createSymbolicLink(atPath: root.appending(path: "Art/Link.pdf").path, withDestinationPath: "Two.pdf")
        try FileManager.default.createSymbolicLink(atPath: root.appending(path: "Linked").path, withDestinationPath: "Art")
        try Data().write(to: root.appending(path: "Art/Empty.pdf"))
        let places = ["Art/Two.pdf": true, "Papers/Deep/Three.epub": true, "Art/Gone.pdf": false, "Art/Link.pdf": false,
                      "Linked/Two.pdf": false, "Art/Empty.pdf": false, "Art": false]
        for (file, isThere) in places {
            let book = Book(id: 1, key: file, title: "", author: "", topic: "", tags: [], autoTopic: false, files: [file],
                            markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
            #expect(mover.isThere(book) == isThere, "\(file)")
        }
    }

    /// The person may keep things of their own in a folder of that name: they are not brought "back", nor tidied away.
    @Test func whatThePersonKeepsInTheFolderIsNotTouched() throws {
        try make(root, "_Duplicates/thesis.pdf")
        try FileManager.default.createDirectory(at: root.appending(path: "_Duplicates/Mine/Empty"), withIntermediateDirectories: true)
        #expect(mover.settle([], as: [one]) == [one])
        #expect(mover.settle([one], as: []).isEmpty)
        #expect(has(root, "Art/One.pdf") && has(root, "_Duplicates/thesis.pdf") && has(root, "_Duplicates/Mine/Empty") && !has(root, "thesis.pdf"))
    }

    /// A library that came with a link under that name would have the person's books moved wherever it leads.
    @Test func nothingIsMovedThroughALinkedFolder() throws {
        let elsewhere = root.deletingLastPathComponent().appending(path: "Elsewhere", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appending(path: "_Duplicates"), withDestinationURL: elsewhere)
        #expect(mover.settle([], as: [one]).isEmpty)
        #expect(has(root, "Art/One.pdf") && has(root, "Art/One/One.md"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path).isEmpty)
    }

    /// A link moved to another folder points nowhere, and then the book cannot come back.
    @Test func aLinkIsNotMoved() throws {
        try make(root, "Store/Real.pdf")
        try FileManager.default.createSymbolicLink(atPath: root.appending(path: "Art/Link.pdf").path, withDestinationPath: "../Store/Real.pdf")
        let link = Copy(key: "Art/Link", moves: [Move(from: "Art/Link.pdf", to: "_Duplicates/Art/Link.pdf")])
        #expect(mover.settle([], as: [link]).isEmpty)
        #expect(has(root, "Art/Link.pdf") && !has(root, "_Duplicates"))
    }

    /// A book filed in a copy's folder since the library was last read would go with it, to a folder of things to delete.
    @Test func aFolderWithABookTheIndexDoesNotKnowStays() throws {
        let copy = Book(id: 1, key: "Art/One", title: "One", author: "", topic: "", tags: [], autoTopic: false, files: ["Art/One.pdf"],
                        markdown: ["Art/One/One.md"], folder: "Art/One", images: 0, pages: 10, added: .distantPast)
        #expect(mover.plan(for: copy, among: [copy]) == one.moves)
        try make(root, "Art/One/New Book.epub")
        #expect(mover.plan(for: copy, among: [copy]).isEmpty)
    }
}
