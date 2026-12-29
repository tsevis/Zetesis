import SwiftUI

/// The colours of what grows.
enum Plant {
    static let leaf = Color(.sRGB, red: 0.50, green: 0.66, blue: 0.33)
    static let stem = Color(.sRGB, red: 0.42, green: 0.58, blue: 0.28)
    static let root = Color(.sRGB, red: 0.62, green: 0.605, blue: 0.58)
    static let wood = [Color(.sRGB, red: 0.855, green: 0.835, blue: 0.80), Color(.sRGB, red: 0.77, green: 0.745, blue: 0.705)]
}

/// One paper as a plant: over the ground the papers of the library that grew from it, under it those it rests on.
struct PaperPlant: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let read: (Book) -> Void
    @State private var showsAllRoots = false

    /// Of many only the first, those most built on; the list has room for all.
    private static let most = 6

    var body: some View {
        let papers = model.papers
        let shoots = papers.after(book.id), roots = papers.before(book.id)
        if shoots.isEmpty && roots.isEmpty {
            Text("None of your other papers cites it, and it cites none of them.").font(.callout).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if !shoots.isEmpty {
                    HStack {
                        Text("Shoots").font(.headline)
                        Text("Your papers that build on it: \(shoots.count)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 4)
                        if shoots.count > Self.most { Button("See All") { model.showPapers(.buildingOn(book.id)) }.buttonStyle(.houseLink).font(.caption) }
                    }
                    .padding(.bottom, 8)
                    // The most built on is nearest to the ground.
                    Growth(books: books(shoots.prefix(Self.most)), isUp: true, read: read)
                }
                ground
                if !roots.isEmpty {
                    Growth(books: books(showsAllRoots ? roots[...] : roots.prefix(Self.most)), isUp: false, read: read)
                    HStack {
                        Text("Roots").font(.headline)
                        Text("Of your papers, it builds on: \(roots.count)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 4)
                        if roots.count > Self.most && !showsAllRoots { Button("See All") { showsAllRoots = true }.buttonStyle(.houseLink).font(.caption) }
                    }
                    .padding(.top, 8)
                }
            }
        }
    }

    private var ground: some View {
        Text(model.paperNames(book)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Paper.ink.opacity(0.8)).lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(LinearGradient(colors: Plant.wood, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 3))
    }

    private func books(_ ids: ArraySlice<Int64>) -> [Book] { ids.compactMap { model.booksByID[$0] } }
}

/// The papers at both sides of a stem or of a root, in twos from the ground on.
private struct Growth: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]
    let isUp: Bool
    let read: (Book) -> Void

    private static let height = 60.0, gap = 12.0, gutter = 34.0, clear = 16.0

    var body: some View {
        let rows = stride(from: 0, to: books.count, by: 2).map { Array(books[$0..<min($0 + 2, books.count)]) }
        VStack(spacing: Self.gap) {
            ForEach(isUp ? rows.reversed() : rows, id: \.first?.id) { row in
                HStack(spacing: Self.gutter) {
                    ForEach(row) { card($0) }
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
        .padding(isUp ? .bottom : .top, Self.clear)
        .background { Canvas { context, size in draw(in: context, size) }.accessibilityHidden(true) }
    }

    private func card(_ book: Book) -> some View {
        Button { model.showPaper(book) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.paperTitle(book)).font(.system(size: 12, weight: .medium, design: .serif)).lineLimit(2)
                Text(model.paperNames(book)).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Self.height)
            .background(RoomTrim(), in: RoundedRectangle(cornerRadius: 6))
            .background(RoomCard(), in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder((isUp ? Plant.stem : Plant.root).opacity(0.55), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: "\(model.paperTitle(book))\n\(model.paperByline(book))"))
        .contextMenu { PaperMenu(book: book) { read(book) } }
    }

    /// A stem from the ground to the last pair, with a twig to each paper. A root is the same, turned over.
    private func draw(in context: GraphicsContext, _ size: CGSize) {
        let middle = size.width / 2, edge = Self.gutter / 2
        // Everything is measured from the ground.
        let at = { (x: Double, up: Double) in CGPoint(x: x, y: isUp ? size.height - up : up) }
        let color = GraphicsContext.Shading.color(isUp ? Plant.stem : Plant.root)
        for n in books.indices {
            let row = Double(n / 2), side = n.isMultiple(of: 2) ? -1.0 : 1.0
            let reach = Self.clear + row * (Self.height + Self.gap) + Self.height / 2
            var twig = Path()
            twig.move(to: at(middle, 0))
            twig.addLine(to: at(middle, reach - 20))
            twig.addQuadCurve(to: at(middle + side * edge, reach), control: at(middle, reach - 3))
            context.stroke(twig, with: color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }
}
