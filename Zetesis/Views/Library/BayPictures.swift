import SwiftUI

/// The books of each bay in one picture, made once and moved about with the wall: from afar only their colours,
/// near enough also what their backs say.
@MainActor @Observable
final class BayPictures {
    /// How fine a picture is, in pixels to a centimetre.
    enum Grain: Double, CaseIterable {
        case far = 3, near = 6, close = 12

        static func needed(_ density: Double) -> Grain { allCases.first { $0.rawValue >= density * 0.85 } ?? .close }
    }

    private struct Key: Hashable {
        let bay: Int, grain: Grain
    }

    /// A picture, and what colours and light it was made in.
    private struct Made {
        let image: CGImage, stamp: Int
    }

    private var made: [Key: Made] = [:]
    /// The bays whose books can be seen already.
    var count: Int { made.keys.count { $0.grain == .far } }

    /// The finest there is, up to what is asked for.
    func picture(of bay: LibraryHall.Bay, _ grain: Grain) -> CGImage? {
        let id = Self.id(bay)
        return Grain.allCases.reversed().lazy.filter { $0.rawValue <= grain.rawValue }.compactMap { self.made[Key(bay: id, grain: $0)]?.image }.first
    }

    /// Makes what is missing: all bays from afar, then those in view as fine as they are seen. Fine ones out of view are let go.
    /// - Parameter stamp: changes with the light and the books' colours. The old pictures stay until the new ones are made.
    func make(_ hall: LibraryHall, seen: [LibraryHall.Bay], grain: Grain, stamp: Int, shade: CGImage?, art: (LibraryHall.Place, Grain) -> BookArt?) async {
        let filled = hall.bays.filter { !$0.books.isEmpty }
        let all = Set(filled.map(Self.id)), near = Set(seen.map(Self.id))
        let kept = made.filter { all.contains($0.key.bay) && ($0.key.grain == .far || near.contains($0.key.bay) && $0.key.grain.rawValue <= grain.rawValue) }
        if kept.count < made.count { made = kept }
        for (bays, grain) in [(filled, Grain.far), (seen, grain)] {
            for bay in bays where !bay.books.isEmpty && made[Key(bay: Self.id(bay), grain: grain)]?.stamp != stamp {
                guard !Task.isCancelled else { return }
                if let image = draw(bay, grain, shade, art) { made[Key(bay: Self.id(bay), grain: grain)] = Made(image: image, stamp: stamp) }
                // Between two pictures the window goes on.
                await Task.yield()
            }
        }
    }

    private func draw(_ bay: LibraryHall.Bay, _ grain: Grain, _ shade: CGImage?, _ art: (LibraryHall.Place, Grain) -> BookArt?) -> CGImage? {
        let books = bay.books.compactMap { place in art(place, grain).map { (place.frame.offsetBy(dx: -bay.frame.minX, dy: -bay.frame.minY), $0) } }
        let renderer = ImageRenderer(content: BayOfBooks(books: books, shade: shade, isFar: grain == .far))
        renderer.scale = grain.rawValue / BayOfBooks.scale
        return renderer.cgImage
    }

    /// The same books at the same place are the same picture.
    private static func id(_ bay: LibraryHall.Bay) -> Int {
        var hasher = Hasher()
        hasher.combine(bay.column)
        hasher.combine(bay.row)
        for book in bay.books {
            hasher.combine(book.id)
            hasher.combine(book.frame.width)
            hasher.combine(book.frame.height)
        }
        return hasher.finalize()
    }
}

/// The shelves of a bay with nothing but its books: their shadow on the case behind them, and its light on them.
private struct BayOfBooks: View {
    let books: [(frame: CGRect, art: BookArt)]
    let shade: CGImage?
    let isFar: Bool

    /// Points to a centimetre: what a title is set for.
    static let scale = 6.0
    private static let shadow = 5.0

    var body: some View {
        let shelves = HallPlan.books, scale = Self.scale
        Canvas { context, size in
            var context = context
            for shelf in 0..<HallPlan.shelves { cast(context, on: shelf) }
            for book in books {
                let rect = Self.placed(book.frame)
                if isFar { BookArt.drawFarSpine(book.art.traits.spine, context, in: rect) } else { book.art.drawSpine(context, in: rect) }
            }
            guard let shade else { return }
            context.blendMode = .sourceAtop
            context.draw(Image(decorative: shade, scale: 1), in: CGRect(origin: .zero, size: size))
        }
        .frame(width: shelves.width * scale, height: shelves.height * scale)
    }

    static func placed(_ frame: CGRect) -> CGRect {
        CGRect(x: (frame.minX - HallPlan.books.minX) * scale, y: (frame.minY - HallPlan.books.minY) * scale, width: frame.width * scale, height: frame.height * scale)
    }

    /// The dark behind a row of books, and the shadow of the last one on the empty shelf.
    private func cast(_ context: GraphicsContext, on shelf: Int) {
        let top = Double(shelf) * HallPlan.step * Self.scale, board = top + HallPlan.step * Self.scale
        let row = books.map { Self.placed($0.frame) }.filter { abs($0.maxY - board) < 1 }
        guard let last = row.last, let first = row.first else { return }
        let highest = row.map(\.minY).min() ?? last.minY
        let behind = CGRect(x: first.minX, y: highest - 4, width: last.maxX - first.minX, height: board - highest + 4)
        var soft = context
        soft.addFilter(.blur(radius: Self.shadow))
        soft.fill(Path(behind), with: .color(.black.opacity(0.62)))
        soft.fill(Path(CGRect(x: last.maxX - 4, y: last.minY + 6, width: 14, height: last.height - 6)), with: .color(.black.opacity(0.5)))
    }
}
