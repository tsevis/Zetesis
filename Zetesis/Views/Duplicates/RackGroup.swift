import SwiftUI

/// The copies of one book on the rack, between two bookends, over the card that says what they are to
/// one another. The copy to keep wears a ribbon once the files have been read.
struct RackGroup: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let group: LibraryReport.DuplicateGroup
    let balloon: CopyBalloonDesk
    @State private var place = ShelfPlace()

    var body: some View {
        let books = model.copies(of: group), choice = model.choice(among: group)
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                Bookend(isLeading: true)
                ForEach(books) { book in
                    CartCover(book: book, height: Rack.bookHeight, isSelected: model.selectedBookIDs.contains(book.id))
                        .overlay(alignment: .top) {
                            if choice.keep == book.id, choice.reason != .unread { KeepRibbon().offset(y: -Rack.headroom + 8) }
                        }
                        .onTapGesture(count: 2) {
                            openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
                        }
                        .help(book.mainFile ?? book.title)
                }
                Bookend(isLeading: false)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CopyBalloonDesk.space)) } action: { place.frame = $0 }
            RackCard(text: group.kind.label, count: books.count).frame(height: ShelfCase.front).frame(height: ShelfCase.foot, alignment: .bottom)
        }
        .contentShape(Rectangle())
        .onHover { isOver in
            if isOver { balloon.point(at: group, anchor: place.frame, tail: tail(books, keep: choice.keep)) } else { balloon.leave() }
        }
        .onTapGesture { balloon.point(at: group, anchor: place.frame, tail: tail(books, keep: choice.keep)) }
        .task(id: group) { model.readCopies(of: group) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(books.first?.title ?? ""), \(group.kind.label)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { balloon.point(at: group, anchor: place.frame, tail: tail(books, keep: choice.keep)) }
    }

    /// Where the balloon speaks from: the copy to keep, or the middle of the group while none is known.
    private func tail(_ books: [Book], keep: Int64?) -> Double {
        var x = place.frame.minX + Rack.bookend
        for book in books {
            let wide = CartBookFace.size(of: model.covers.traits(for: book), height: Rack.bookHeight).width + 2 * CartBookFace.margin
            if book.id == keep { return x + wide / 2 }
            x += wide
        }
        return place.frame.midX
    }
}
