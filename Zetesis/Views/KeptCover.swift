import SwiftUI

/// The cover the shelves keep for a book, or a plain one until it is made.
struct KeptCover: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let size: CoverDesk.Size
    @State private var cover: CGImage?

    var body: some View {
        Group {
            if let cover {
                Image(decorative: cover, scale: 1).resizable().aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 3).fill(.quaternary)
                    .overlay(Image(systemName: "book.closed").foregroundStyle(.tertiary))
            }
        }
        // Asked for again once the cover is made, or once the covers kept from before are read.
        .task(id: Wanted(book: book.id, isKnown: model.covers.traits[book.key] != nil)) {
            let kept = await model.covers.picture(book.key, size)
            if !Task.isCancelled { cover = kept }
        }
    }

    private struct Wanted: Equatable {
        let book: Int64
        let isKnown: Bool
    }
}
