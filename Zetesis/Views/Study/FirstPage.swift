import SwiftUI

/// The first page of a paper, small, beside its title.
struct FirstPage: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    var height = 112.0
    @State private var picture: CGImage?

    /// The width of its place for the height; a page of another shape stands at its foot.
    nonisolated static let aspect = 0.77

    private var size: CGSize { CGSize(width: height * Self.aspect, height: height) }

    var body: some View {
        Group {
            if let picture {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high).scaledToFit()
            } else {
                PaperSheet(title: model.paperTitle(book), byline: model.paperByline(book), size: size)
            }
        }
        .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.22), radius: 4, x: 1, y: 2)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .accessibilityHidden(true)
        .task(id: book.key) {
            guard let library = model.library else { return }
            let front = model.papers.entry(book.id)?.front ?? 1
            let found = await model.covers.firstPage(of: book, number: front, library: library)
            if !Task.isCancelled { picture = found }
        }
    }
}
