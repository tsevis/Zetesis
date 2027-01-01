import Foundation
import Testing

/// Opening a program that a library brought with it would run it.
struct BookOpeningTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "opening-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder.appending(path: "Tool.app/Contents"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appending(path: "Plates"), withIntermediateDirectories: true)
        for name in ["Book.pdf", "run.command"] { try Data().write(to: folder.appending(path: name)) }
        for (name, target) in [("Alias.pdf", "Book.pdf"), ("App.pdf", "Tool.app"), ("Script.pdf", "run.command")] {
            try FileManager.default.createSymbolicLink(at: folder.appending(path: name), withDestinationURL: folder.appending(path: target))
        }
    }

    @Test("A book opens, also through a link; a program does not, whatever name leads to it")
    func files() {
        #expect(["Book.pdf", "Alias.pdf", "App.pdf", "Script.pdf", "run.command"].filter { BookOpening.canOpen(file: folder.appending(path: $0)) }
            == ["Book.pdf", "Alias.pdf"])
    }

    /// The Mac decides what to do with a folder by its name, and a program may register for that name.
    @Test("A folder that goes by a book's name is no book, also through a link")
    func folderNamedAsABook() throws {
        try FileManager.default.createDirectory(at: folder.appending(path: "Folder.pdf"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "Leads.pdf"), withDestinationURL: folder.appending(path: "Folder.pdf"))
        #expect(["Folder.pdf", "Leads.pdf"].filter { BookOpening.canOpen(file: folder.appending(path: $0)) }.isEmpty)
    }

    @Test("A folder opens; a folder that is a program does not")
    func folders() {
        #expect(["Plates", "Tool.app", "Gone"].filter { BookOpening.canOpen(folder: folder.appending(path: $0)) } == ["Plates"])
    }
}
