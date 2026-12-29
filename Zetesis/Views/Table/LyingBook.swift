import SwiftUI

/// A book that lies on the table with its cover up, over its own other copies. The light comes from the upper left.
struct LyingBook: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let size: CGSize
    /// Under it.
    var copies = 0
    var isRaised = false
    var isChosen = false
    @State private var picture: CGImage?

    private static let paper = Color(.sRGB, red: 0.92, green: 0.915, blue: 0.90)
    /// More copies than these make no higher pile.
    private static let mostUnder = 2

    var body: some View {
        let art = BookArt(book: book, traits: model.covers.traits(for: book), picture: picture)
        let thick = max(size.height * 0.022, 1.5)
        ZStack {
            ForEach((0..<min(copies, Self.mostUnder)).reversed(), id: \.self) { n in
                RoundedRectangle(cornerRadius: 1.5).fill(art.traits.spine.color)
                    .rotationEffect(.degrees(n.isMultiple(of: 2) ? 3.2 : -2.6))
                    .shadow(color: .black.opacity(0.35), radius: 3, x: 2, y: 2)
            }
            // The lower board and the pages between the two, seen a little at the right and the bottom.
            RoundedRectangle(cornerRadius: 1.5).fill(art.traits.spine.color).offset(x: thick, y: thick)
                .shadow(color: .black.opacity(isRaised ? 0.42 : 0.5), radius: isRaised ? 12 : 5, x: isRaised ? 8 : 4, y: isRaised ? 10 : 4)
            Rectangle().fill(Self.paper).padding(.leading, thick).padding(.top, thick).offset(x: thick * 0.5, y: thick * 0.5)
            Canvas { context, size in art.drawFlat(context, in: CGRect(origin: .zero, size: size)) }
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
                .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(isChosen ? Paper.thread : .white.opacity(0.14), lineWidth: isChosen ? 3 : 0.5) }
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(isRaised ? 1.05 : 1)
        .animation(.snappy(duration: 0.18), value: isRaised)
        .contentShape(Rectangle())
        // Asked again when the cover is made, which is when its traits arrive.
        .task(id: "\(book.key)#\(model.covers.traits[book.key] != nil)") {
            let found = await model.covers.picture(book.key, .full)
            if !Task.isCancelled { picture = found }
        }
    }
}
