import SwiftUI

/// A table seen from above: a book in the middle, and round it the books that have to do with it, each side for a
/// reason of its own. A click on one of them puts it in the middle, and its own company comes.
struct RoundTableView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.openWindow) private var openWindow
    @State private var hovered: Int64?

    /// The table is as pale by night, under its lamp.
    private static let ink = House.ink
    /// Its colour in the middle, for a halo that keeps words apart from the grain.
    private static let oak = Color(.sRGB, red: 0.84, green: 0.82, blue: 0.79)

    /// One of the books on the table.
    private struct Place: Identifiable {
        let book: Book, box: CGRect, side: Company.Side?
        var id: Int64 { book.id }
    }

    var body: some View {
        GeometryReader { geometry in
            let table = RoundTable(room: geometry.size, top: RoomStrip<Int, EmptyView>.height)
            let places = places(table)
            ZStack {
                Image(nsImage: Stage.photograph(colorScheme == .dark ? "RoundTableNight" : "RoundTableDay"))
                    .resizable().interpolation(.high)
                    .frame(width: table.photograph.width, height: table.photograph.height)
                    .position(x: table.photograph.midX, y: table.photograph.midY)
                    .onTapGesture { model.selectedBookIDs = [] }
                    .accessibilityHidden(true)
                if model.table.company != nil { words(table) }
                ForEach(places) { place in
                    lying(place, table)
                        .transition(reducesMotion ? .opacity : .modifier(active: FromTheEdge(place: place.box, table: table, isAway: true),
                                                                         identity: FromTheEdge(place: place.box, table: table, isAway: false)))
                        .zIndex(place.side == nil ? 2 : place.id == hovered ? 1 : 0)
                }
                if let place = places.first(where: { $0.id == hovered && $0.side != nil }) { card(place, table).zIndex(3) }
            }
        }
        .clipped()
        .task(id: model.tableStamp) { await lay() }
        .onChange(of: model.selectedBook?.id) { _, chosen in
            if let chosen, chosen != model.table.trail.host { model.table.seat(chosen) }
        }
        .onExitCommand { model.selectedBookIDs = [] }
    }

    private func lay() async {
        if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        guard let company = await model.companyAtTheTable(), !Task.isCancelled else { return }
        hovered = nil
        withAnimation(reducesMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.5)) { model.table.lay(company) }
        model.table.seat(company.host)
        // What is told of at the side is the book in the middle.
        if !model.selectedBookIDs.isEmpty { model.selectedBookIDs = [company.host] }
    }

    private func places(_ table: RoundTable) -> [Place] {
        guard let company = model.table.company, let host = model.booksByID[company.host] else { return [] }
        let round = Company.Side.allCases.flatMap { side in
            let books = model.table.seated(side).compactMap { model.booksByID[$0] }
            return books.enumerated().map { Place(book: $1, box: table.box(side, $0, of: books.count), side: side) }
        }
        return round + [Place(book: host, box: table.hostBox, side: nil)]
    }

    // MARK: - Books

    private func lying(_ place: Place, _ table: RoundTable) -> some View {
        let traits = model.covers.traits(for: place.book)
        let frame = RoundTable.cover(traits.aspect, in: place.box), isHost = place.side == nil
        return LyingBook(book: place.book, size: frame.size, copies: isHost ? model.table.company?.copies ?? 0 : 0,
                         isRaised: place.id == hovered, isChosen: isHost && !model.selectedBookIDs.isEmpty)
            .onHover { isOver in
                if isOver { hovered = place.id } else if hovered == place.id { hovered = nil }
            }
            .gesture(TapGesture(count: 2).onEnded { if isHost { read(place.book) } })
            .simultaneousGesture(TapGesture().onEnded { choose(place) })
            .contextMenu {
                if !isHost {
                    Button("Put in the Middle") { model.table.seat(place.id) }
                    Divider()
                }
                OpenBookButtons(book: place.book, read: { read(place.book) })
                AuthorButtons(book: place.book)
                MoveToTopicMenu(books: [place.book])
            }
            .help(isHost ? Text("Click to see more about it. Double-click to read it.") : Text(verbatim: ""))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [place.book.title, place.book.author].filter { !$0.isEmpty }.joined(separator: ", ")))
            .accessibilityHint(place.side.map { Text($0.title(1)) } ?? Text("In the middle of the table"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { choose(place) }
            .position(x: frame.midX, y: frame.midY)
    }

    private func choose(_ place: Place) {
        if place.side != nil {
            model.table.seat(place.id)
        } else {
            model.selectedBookIDs = model.selectedBookIDs.isEmpty ? [place.id] : []
        }
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }

    // MARK: - Words

    private func words(_ table: RoundTable) -> some View {
        let size = min(max(table.radius * 0.046, 12), 23)
        return Group {
            ForEach(Company.Side.allCases) { side in
                let count = model.table.company?[side].count ?? 0
                if count > 0 { SideWords(side: side, count: count, size: size).placed(in: table.words(side)) }
            }
            if let host = model.table.company.flatMap({ model.booksByID[$0.host] }) {
                VStack(spacing: size * 0.12) {
                    Text(host.title).font(.system(size: size * 1.12, weight: .semibold, design: .serif)).lineLimit(2).minimumScaleFactor(0.7)
                    if !host.author.isEmpty { Text(host.author).font(.system(size: size * 0.78)).opacity(0.75).lineLimit(1) }
                    if model.table.company?.isEmpty == true {
                        Text("Zetesis knows of no company for this book yet.").font(.system(size: size * 0.78)).italic().opacity(0.75)
                    }
                }
                .multilineTextAlignment(.center)
                .placed(in: table.name)
                .id(host.id)
                .transition(.opacity)
            }
        }
        .foregroundStyle(Self.ink)
        .shadow(color: Self.oak.opacity(0.9), radius: 3)
    }

    /// The name of the book under the pointer, on the side of it that is nearer to the middle.
    private func card(_ place: Place, _ table: RoundTable) -> some View {
        let isLow = place.box.midY > table.centre.y
        let size = CGSize(width: 250, height: 74), gap = 10.0
        let x = min(max(place.box.midX, size.width / 2 + 8), table.room.width - size.width / 2 - 8)
        let y = isLow ? place.box.minY - gap - size.height / 2 : place.box.maxY + gap + size.height / 2
        return VStack(spacing: 2) {
            Text(place.book.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            if !place.book.author.isEmpty { Text(place.book.author).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .floating(in: RoundedRectangle(cornerRadius: 12))
        .frame(width: size.width, height: size.height, alignment: isLow ? .bottom : .top)
        .position(x: x, y: y)
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

extension Company.Side {
    /// What the books of this side have to do with the one in the middle.
    var name: LocalizedStringKey {
        switch self {
        case .leansOn: "It leans on these"
        case .leansOnIt: "These lean on it"
        case .author: "By the same author"
        case .alike: "They speak of the same"
        }
    }

    func title(_ count: Int) -> LocalizedStringKey {
        switch self {
        case .leansOn: "Books it cites: \(count)"
        case .leansOnIt: "Books that cite it: \(count)"
        case .author: "Books: \(count)"
        case .alike: "Alike in meaning: \(count)"
        }
    }
}

/// The words of a side; where more books wait than have a place, a click lets the next ones sit.
private struct SideWords: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let side: Company.Side
    let count: Int
    let size: Double

    var body: some View {
        VStack(spacing: size * 0.18) {
            Text(side.name).font(.system(size: size, weight: .semibold, design: .serif)).lineLimit(2).minimumScaleFactor(0.75)
            Text(side.title(count)).font(.system(size: size * 0.72)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.75)
            if count > RoundTable.seats {
                Button { withAnimation(reducesMotion ? nil : .smooth(duration: 0.42)) { model.table.turn(side) } } label: {
                    Label("The Next Ones", systemImage: "arrow.clockwise").font(.system(size: size * 0.72, weight: .semibold)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Paper.thread)
            }
        }
        .multilineTextAlignment(.center)
    }
}

/// A book comes to its place from the edge of the table, and goes back there.
private struct FromTheEdge: ViewModifier {
    let place: CGRect, table: RoundTable, isAway: Bool
    private static let far = 0.55

    func body(content: Content) -> some View {
        content
            .offset(x: isAway ? (place.midX - table.centre.x) * Self.far : 0, y: isAway ? (place.midY - table.centre.y) * Self.far : 0)
            .opacity(isAway ? 0 : 1)
    }
}

private extension View {
    func placed(in box: CGRect) -> some View { frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY) }
}
