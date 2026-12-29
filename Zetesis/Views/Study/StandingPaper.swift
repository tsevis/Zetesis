import SwiftUI

/// A paper on its shelf: its first page, how many of the others build on it, and its name on the rail under it.
struct StandingPaper: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let book: Book
    let read: () -> Void
    @State private var picture: CGImage?
    @State private var isHovered = false

    private static let tallest = 226.0, widest = 176.0
    /// Of a paper whose first page has no picture yet.
    private static let aspect = 0.76

    var body: some View {
        let isChosen = model.selectedBookIDs == [book.id]
        VStack(spacing: 0) {
            page
                .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(isChosen ? Paper.thread : .black.opacity(0.10), lineWidth: isChosen ? 3 : 0.5) }
                .background { leaves }
                .shadow(color: .black.opacity(isHovered ? 0.34 : 0.26), radius: isHovered ? 11 : 6, x: 2, y: 4)
                .overlay(alignment: .topTrailing) { number }
                .overlay(alignment: .topLeading) { ribbon }
                .offset(y: isHovered || isChosen ? -5 : 0)
                .frame(height: RackShelf.lip + RackShelf.hidden, alignment: .bottom)
            name.frame(height: RackShelf.height - RackShelf.rail).padding(.top, RackShelf.rail - RackShelf.lip - RackShelf.hidden)
        }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .animation(.snappy(duration: 0.18), value: isChosen)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .gesture(TapGesture(count: 2).onEnded(read))
        .simultaneousGesture(TapGesture().onEnded { model.selectedBookIDs = [book.id] })
        .draggable(BookDrag.payload(book.id))
        .contextMenu { PaperMenu(book: book, read: read) }
        .help(Text("\(model.paperTitle(book))\nClick to see what it is about. Double-click to read it."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [model.paperTitle(book), model.paperByline(book)].filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selectedBookIDs = [book.id] }
        .task(id: book.key) {
            guard let library = model.library else { return }
            let front = model.papers.entry(book.id)?.front ?? 1
            let found = await model.covers.firstPage(of: book, number: front, library: library)
            if !Task.isCancelled { picture = found }
        }
    }

    @ViewBuilder
    private var page: some View {
        if let picture {
            let size = Self.size(of: picture)
            Image(decorative: picture, scale: 1).resizable().interpolation(.high).frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
        } else {
            PaperSheet(title: model.paperTitle(book), byline: model.paperByline(book),
                       size: CGSize(width: Self.tallest * Self.aspect, height: Self.tallest))
        }
    }

    private static func size(of picture: CGImage) -> CGSize {
        let aspect = Double(picture.width) / Double(max(picture.height, 1))
        let width = min(widest, tallest * aspect)
        return CGSize(width: width, height: width / aspect)
    }

    /// The pages under the first, a little out of line.
    private var leaves: some View {
        ForEach(1..<3) { n in
            RoundedRectangle(cornerRadius: 1.5).fill(Paper.sheet[1])
                .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
                .offset(x: Double(n) * 1.4, y: Double(n) * -0.6)
        }
    }

    @ViewBuilder
    private var number: some View {
        let count = model.papers.weight(book.id)
        if count > 0 {
            Text(count, format: .number).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 8).frame(minWidth: 26, minHeight: 24)
                .background(Paper.thread, in: Capsule())
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .offset(x: 10, y: -9)
                .help("Your papers that build on it: \(count)")
        }
    }

    @ViewBuilder
    private var ribbon: some View {
        if model.isKeptForLater(book) {
            Image(systemName: "bookmark.fill").font(.system(size: 19)).foregroundStyle(Paper.thread)
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1).offset(x: 9, y: -4)
        }
    }

    private var name: some View {
        VStack(spacing: 2) {
            Text(model.paperTitle(book)).font(.system(size: 12.5, weight: .semibold, design: .serif)).lineLimit(2)
                .multilineTextAlignment(.center).lineSpacing(-1)
            Text(model.paperNames(book)).font(.system(size: 11)).opacity(0.68).lineLimit(1)
            Spacer(minLength: 0)
        }
        .foregroundStyle(RackShelf.ink(colorScheme))
        .padding(.top, 7)
    }
}
