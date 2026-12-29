import SwiftUI

/// In which library the books stand in the first room.
struct LookSettings: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage(LibraryStyle.key) private var chosen = LibraryStyle.national
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: LibraryStyle.allCases.count)
    /// So many books fill the shelves of a picture.
    private static let shown = 360

    var body: some View {
        GuideTitle(title: "Choose your library", text: "Your books stand in it in the first room. Its lamps are lit when your Mac is in dark mode.")
        let books = Array(model.booksByTitle.prefix(Self.shown))
        LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 14) {
            ForEach(LibraryStyle.allCases) { style in
                Button { chosen = style } label: { StyleCard(style: style, isChosen: style == chosen, books: books) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(style == chosen ? .isSelected : [])
            }
        }
        GuideRow(icon: "hand.draw", title: Text("A wall without end"),
                 text: Text("Drag to walk along the shelves, pinch or scroll to come nearer, click a book to go to it.")) {}
    }
}

private struct StyleCard: View {
    let style: LibraryStyle
    let isChosen: Bool
    let books: [Book]
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StylePicture(style: style, books: books)
                .aspectRatio(0.86, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(isChosen ? House.accent : .black.opacity(0.15), lineWidth: isChosen ? 3 : 0.5) }
                .shadow(color: .black.opacity(isHovered ? 0.35 : 0.2), radius: isHovered ? 9 : 4, y: isHovered ? 5 : 2)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(style.title).font(.system(size: 15, weight: .semibold, design: .serif))
                if isChosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(House.accent) }
            }
            Text(style.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
    }
}

/// Two bays of a library with books of the person's own.
private struct StylePicture: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    let style: LibraryStyle
    let books: [Book]
    @State private var photograph: HallPhotograph?

    /// The part of the storey that is seen: from the lamps to the rail.
    private static let part = CGRect(x: 0, y: 8, width: 200, height: 236)

    var body: some View {
        // Read here: what only the canvas reads does not make it draw again.
        let seen = photograph
        let hall = LibraryHall([.init(name: "", volumes: books.map {
            .init(id: $0.id, width: ShelfPlan.thickness(of: $0), height: model.covers.traits(for: $0).height ?? CoverTraits.defaultHeight)
        })], in: CGSize(width: 1000, height: HallPlan.storey))
        let colours = Dictionary(books.map { ($0.id, model.covers.traits(for: $0).spine) }) { first, _ in first }
        Canvas { context, size in
            let scale = max(size.width / Self.part.width, size.height / Self.part.height)
            guard let level = seen?.level(for: scale * displayScale) else { return }
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.part.minX, y: -Self.part.minY)
            context.draw(Image(decorative: level.image, scale: 1), in: CGRect(x: 0, y: 0, width: 2 * HallPlan.bay, height: HallPlan.storey))
            for bay in hall.bays.prefix(HallPlan.baysInPicture) {
                context.drawLayer { layer in
                    for place in bay.books { if let colour = colours[place.id] { BookArt.drawFarSpine(colour, layer, in: place.frame) } }
                    guard let shade = seen?.shade else { return }
                    layer.blendMode = .sourceAtop
                    layer.draw(Image(decorative: shade, scale: 1), in: HallPlan.books.offsetBy(dx: bay.frame.minX, dy: 0))
                }
            }
        }
        .background(Color(.sRGB, red: 0.16, green: 0.162, blue: 0.168))
        .task(id: colorScheme) { photograph = await .read(style, isDark: colorScheme == .dark) }
        .accessibilityHidden(true)
    }
}

extension LibraryStyle {
    var title: LocalizedStringKey {
        switch self {
        case .national: "National Library"
        case .university: "Reading Room"
        case .dexion: "Steel Stacks"
        }
    }

    var text: LocalizedStringKey {
        switch self {
        case .national: "Smoked oak, galleries behind black iron and steel, a lamp over every bay."
        case .university: "A university’s oak shelves under limestone arches, with the card catalogue below."
        case .dexion: "The stacks behind the reading room: slotted steel, archive boxes, strip lights."
        }
    }
}
