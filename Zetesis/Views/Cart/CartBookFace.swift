import SwiftUI

/// A book's cover as it stands on a cart, drawn like the covers on the shelves.
struct CartBookFace: View {
    let book: Book
    let traits: CoverTraits
    let picture: CGImage?
    /// The height of the tallest book a cart carries.
    let height: Double
    var isSelected = false

    /// Room the canvas leaves around the cover for its shadow.
    nonisolated static let margin = 6.0
    /// Small books are not drawn smaller than this share of the tallest.
    private nonisolated static let shortest = 0.74

    private var size: CGSize { Self.size(of: traits, height: height) }

    /// The cover's size where the tallest book is `height` tall.
    nonisolated static func size(of traits: CoverTraits, height: Double) -> CGSize {
        let share = min(traits.height ?? CoverTraits.defaultHeight, ShelfPlan.tallest) / ShelfPlan.tallest
        let tall = height * max(share, shortest)
        return CGSize(width: tall * min(max(traits.aspect, 0.5), 1.6), height: tall)
    }

    var body: some View {
        let size = size
        Canvas { context, _ in
            let rect = CGRect(x: Self.margin, y: Self.margin, width: size.width, height: size.height)
            BookArt(book: book, traits: traits, picture: picture).drawCover(context, in: rect)
            if isSelected {
                context.stroke(Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 3),
                               with: .color(.accentColor), lineWidth: 3)
            }
        }
        .frame(width: size.width + 2 * Self.margin, height: size.height + Self.margin)
    }
}
