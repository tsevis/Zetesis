import AppKit
import SwiftUI

/// The menu of a book the library does not have, wherever it is shown: to bring it when it is free, to look for it,
/// or to put it away.
struct WindowBookMenu: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let book: WindowBook
    /// The free scan of it, when there is one.
    let copy: WindowBook?

    var body: some View {
        if let copy { FreeCopyButtons(copy: copy) }
        ForEach(Bookshop.web) { button($0) }
        Menu("Bookshops and Libraries") { ForEach(Bookshop.shops) { button($0) } }
        Divider()
        Button("Copy Title and Author") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString([book.author, book.title, book.year].filter { !$0.isEmpty }.joined(separator: ", "), forType: .string)
        }
    }

    @ViewBuilder
    private func button(_ shop: Bookshop) -> some View {
        if let address = shop.address(of: book) {
            Button(shop == .google ? "Search the Web" : "Look in \(shop.name)") { openURL(address) }
        }
    }
}

private struct FreeCopyButtons: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let copy: WindowBook

    var body: some View {
        Button("Download the PDF…", systemImage: "arrow.down.circle") { model.window.startDownload(copy, into: model.library) }
            .disabled(model.window.downloads[copy.id]?.isRunning == true)
        if let page = copy.scan.flatMap(InternetArchive.page) { Button("See It There", systemImage: "safari") { openURL(page) } }
        Divider()
    }
}
