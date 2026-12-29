import SwiftUI

/// The first page of a paper, small, beside its title.
struct FirstPage: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    @State private var picture: CGImage?

    static let size = CGSize(width: 84, height: 112)

    var body: some View {
        Group {
            if let picture {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high).scaledToFit()
            } else {
                PaperSheet(title: model.paperTitle(book), byline: model.paperByline(book), size: Self.size)
            }
        }
        .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.22), radius: 4, x: 1, y: 2)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .accessibilityHidden(true)
        .task(id: book.key) {
            guard let library = model.library else { return }
            let front = model.papers.entry(book.id)?.front ?? 1
            let found = await model.covers.firstPage(of: book, number: front, library: library)
            if !Task.isCancelled { picture = found }
        }
    }
}
