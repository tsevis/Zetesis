import SwiftUI

/// A cover standing in the window: the picture, or cloth with the title on it, and its shadow on the plinth.
struct WindowCover: View {
    let book: WindowBook
    let picture: NSImage?
    let room: CGSize
    var isChosen = false

    private static let shapes = 0.55...1.05, usualShape = 0.7

    var body: some View {
        let shape = picture.map { min(max($0.size.width / max($0.size.height, 1), Self.shapes.lowerBound), Self.shapes.upperBound) } ?? Self.usualShape
        let height = min(room.height, room.width / shape), size = CGSize(width: height * shape, height: height)
        ZStack {
            if let picture {
                Image(nsImage: picture).resizable().interpolation(.high)
                groove(size)
            } else {
                cloth(size)
            }
        }
        .overlay { LinearGradient(colors: [.white.opacity(0.1), .clear, .black.opacity(0.12)], startPoint: .top, endPoint: .bottom) }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
        .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(isChosen ? Paper.thread : .black.opacity(0.12), lineWidth: isChosen ? 2.5 : 0.5) }
        .shadow(color: .black.opacity(0.3), radius: size.height * 0.03, x: size.height * 0.02, y: size.height * 0.012)
        .background(alignment: .bottom) {
            Ellipse().fill(.black.opacity(0.35)).frame(width: size.width * 1.02, height: size.height * 0.035)
                .blur(radius: size.height * 0.014).offset(y: size.height * 0.015)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [book.title, book.byline].filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }

    /// A binding of its own for a book without a picture: cloth, stamped or with a paper label.
    private func cloth(_ size: CGSize) -> some View {
        let seed = Self.seed(of: book.id), traits = CoverTraits.cloth(seed: Int64(truncatingIfNeeded: seed))
        let foil = traits.mean.luminance > 0.5 ? Color(hex: 0x1D1E20) : Color(hex: 0xEDECE8)
        return ZStack {
            traits.mean.color
            ClothWeave().opacity(0.5)
            LinearGradient(colors: [.white.opacity(0.1), .clear, .black.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
            groove(size)
            Group { if seed % 3 == 0 { labelled(size) } else { stamped(size, foil) } }.padding(.leading, size.width * 0.05)
        }
    }

    /// The title and the author in foil, inside a double rule.
    private func stamped(_ size: CGSize, _ foil: Color) -> some View {
        VStack(spacing: 0) {
            title(size, 0.08)
            Rectangle().frame(width: size.width * 0.14, height: max(size.height * 0.0035, 0.5)).padding(.vertical, size.height * 0.045)
            Spacer(minLength: 0)
            author(size)
        }
        .foregroundStyle(foil)
        .padding(.horizontal, size.width * 0.1)
        .padding(.top, size.height * 0.15)
        .padding(.bottom, size.height * 0.085)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { Rectangle().strokeBorder(foil.opacity(0.85), lineWidth: max(size.height * 0.004, 0.5)).padding(size.width * 0.045) }
        .overlay { Rectangle().strokeBorder(foil.opacity(0.6), lineWidth: max(size.height * 0.002, 0.35)).padding(size.width * 0.07) }
    }

    /// The title and the author printed on a label of white paper.
    private func labelled(_ size: CGSize) -> some View {
        VStack(spacing: size.height * 0.035) {
            title(size, 0.072)
            author(size)
        }
        .foregroundStyle(Color(hex: 0x1D1E20))
        .padding(.horizontal, size.width * 0.06)
        .padding(.vertical, size.height * 0.045)
        .frame(width: size.width * 0.76)
        .background { Rectangle().fill(Color(hex: 0xF7F6F3)).shadow(color: .black.opacity(0.35), radius: 1, y: 0.5) }
        .overlay { Rectangle().strokeBorder(Color(hex: 0x1D1E20).opacity(0.35), lineWidth: max(size.height * 0.003, 0.4)).padding(size.width * 0.025) }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, size.height * 0.16)
    }

    private func title(_ size: CGSize, _ part: Double) -> some View {
        Text(verbatim: book.mainTitle).font(ShopType.face(size.height * part)).lineSpacing(-size.height * 0.004)
            .multilineTextAlignment(.center).lineLimit(5).minimumScaleFactor(0.55)
    }

    private func author(_ size: CGSize) -> some View {
        Text(verbatim: book.surname).font(ShopType.face(size.height * 0.054).italic()).lineLimit(1).minimumScaleFactor(0.6)
    }

    /// The same binding for the same book, every time.
    private static func seed(of text: String) -> UInt64 { text.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 } }

    /// Where the cover folds.
    private func groove(_ size: CGSize) -> some View {
        LinearGradient(colors: [.white.opacity(0.2), .black.opacity(0.18), .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: size.width * 0.05).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The threads of a book's cloth.
private struct ClothWeave: View {
    var body: some View {
        Canvas { context, size in
            let step = 1.5
            var threads = Path()
            for y in stride(from: 0, to: size.height, by: step) { threads.addRect(CGRect(x: 0, y: y, width: size.width, height: step / 2)) }
            for x in stride(from: 0, to: size.width, by: step) { threads.addRect(CGRect(x: x, y: 0, width: step / 2, height: size.height)) }
            context.fill(threads, with: .color(.black.opacity(0.09)))
        }
    }
}
