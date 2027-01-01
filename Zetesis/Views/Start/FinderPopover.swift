import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// The window of the library, to choose books for a shelf, out of this view.
    func finder(isOpen: Binding<Bool>, topic: String, edge: Edge, put: @escaping ([Book]) -> Void) -> some View {
        modifier(FinderPopover(isOpen: isOpen, topic: topic, edge: edge, put: put))
    }
}

private struct FinderPopover: ViewModifier {
    @Environment(LibraryModel.self) private var model
    @Binding var isOpen: Bool
    let topic: String, edge: Edge
    let put: ([Book]) -> Void

    func body(content: Content) -> some View {
        content.popover(isPresented: $isOpen, arrowEdge: edge) {
            LibraryFinder(topic: topic, put: putUp, point: point)
        }
    }

    private func putUp(_ books: [Book], _ files: [URL]) {
        isOpen = false
        model.starts.finder.clear()
        if !books.isEmpty { put(books) }
        model.bringIn(files, for: topic)
    }

    /// A popover goes away when another window comes to the front: it is closed, and opened again with what was found.
    private func point() {
        isOpen = false
        Task {
            let picked = await FolderPicker.chooseBooks()
            if !picked.isEmpty, let library = model.library {
                model.starts.finder.look(at: picked, in: model.booksByTitle, library: library, folders: LibraryFolders.load(for: library))
            }
            isOpen = true
        }
    }
}

extension FolderPicker {
    private static let bookEndings = ["pdf", "epub", "djvu", "txt", "docx", "doc", "rtf", "odt"]

    /// Folders with books, or the files of books, anywhere on the Mac.
    static func chooseBooks() async -> [URL] {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.allowsMultipleSelection) = (true, true, true)
        panel.allowedContentTypes = bookEndings.compactMap { UTType(filenameExtension: $0) }
        panel.prompt = String(localized: "Choose")
        panel.message = String(localized: "A folder with books, or the books themselves")
        return await panel.begin() == .OK ? panel.urls : []
    }
}
