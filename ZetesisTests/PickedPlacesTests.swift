import Foundation
import Testing

/// On a disk of its own making, in the temporary folder.
final class PickedPlacesTests {
    private let disk: URL
    private var library: URL { disk.appending(path: "Library", directoryHint: .isDirectory) }
    private var added: URL { disk.appending(path: "Work/Algorithms", directoryHint: .isDirectory) }
    private var folders: [String: String] { ["Algorithms": added.path(percentEncoded: false)] }

    init() throws {
        disk = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: disk) }

    @discardableResult
    private func file(_ path: String, _ text: String = "x") throws -> URL {
        let url = disk.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func book(_ id: Int64, _ file: String) -> Book {
        Book(id: id, key: "\(id)", title: "\(id)", author: "", topic: "", tags: [], autoTopic: true, files: [file], markdown: [],
             folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    private func look(_ picked: URL..., books: [Book]) -> PickedPlaces {
        PickedPlaces.look(at: picked, for: books, library: library, folders: folders)
    }

    /// The folder of an added folder is not in the library's own, and "Stitching old" begins like "Stitching".
    @Test func aFolderHasTheBooksUnderItAndNotThoseBesideIt() throws {
        let books = [book(1, "Algorithms/Stitching/a.pdf"), book(2, "Algorithms/Stitching/deep/b.pdf"), book(3, "Algorithms/Stitching old/c.pdf"), book(4, "Stitching/d.pdf")]
        try file("Work/Algorithms/Stitching/a.pdf")
        let found = look(added.appending(path: "Stitching", directoryHint: .isDirectory), books: books)
        #expect(found.books == [1, 2])
        #expect(found.pointedBooks.isEmpty && found.strangers.isEmpty)
    }

    /// A link on the desktop to a book of the library would be copied into it a second time.
    @Test func aLinkToABookOfTheLibraryIsThatBook() throws {
        let real = try file("Library/Mosaics/a.pdf"), new = try file("Desk/new.PDF")
        try FileManager.default.createSymbolicLink(at: disk.appending(path: "Desk/link.pdf"), withDestinationURL: real)
        let found = look(disk.appending(path: "Desk", directoryHint: .isDirectory), books: [book(1, "Mosaics/a.pdf")])
        #expect(found.books == [1])
        #expect(found.strangers.map(\.lastPathComponent) == [new.lastPathComponent])
    }

    /// Notes and lists of a program's folder are no books, unless the person points at one.
    @Test func textFilesCountOnlyWhenPointedAt() throws {
        let notes = try file("Code/requirements.txt")
        #expect(look(notes.deletingLastPathComponent(), books: []).strangers.isEmpty)
        #expect(look(notes, books: []).pointedFiles.map(\.lastPathComponent) == ["requirements.txt"])
    }

    /// A file of the library that is not read yet is no stranger: it would stand there twice.
    @Test func aFileOfTheLibraryThatIsNotReadYetIsNotBroughtAgain() throws {
        let waiting = try file("Library/waiting.pdf"), new = try file("Desk/new.pdf")
        #expect(look(waiting, new, books: []).strangers.map(\.lastPathComponent) == ["new.pdf"])
    }

    /// Another file under the same name must not take the place of the first; the same file must not come twice.
    @Test func copiesTakeNoOnesPlace() throws {
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let one = try file("A/book.pdf", "one"), other = try file("B/book.pdf", "other")
        let first = try NewcomerShelf.copy([one], for: "Art/Craft", into: library)
        let second = try NewcomerShelf.copy([other, one], for: "Art/Craft", into: library)
        #expect(first.map(\.lastPathComponent) == ["book.pdf"])
        #expect(second.map(\.lastPathComponent) == ["book 2.pdf", "book.pdf"])
        #expect(try String(contentsOf: #require(first.first), encoding: .utf8) == "one")
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.path).count == 1)
        #expect(FileManager.default.fileExists(atPath: one.path))
    }
}
