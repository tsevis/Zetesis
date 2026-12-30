import simd
import SwiftUI

/// The room of the globe: every book on the country that published it. One can look for those of a language or an author.
struct GlobeRoom: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var globe = model.globe
        ZStack(alignment: .top) {
            GlobeView()
            RoomStrip(places: [RoomPlace("Countries", GlobeTab.countries), RoomPlace("Languages", .languages), RoomPlace("Authors", .authors)],
                      place: $globe.tab) { EmptyView() }
        }
        .task(id: model.globeStamp) { model.makeAtlas() }
    }
}

/// The globe with the names of its countries, turned by a drag and brought nearer by a wheel or a pinch.
private struct GlobeView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var scene = GlobeScene()
    @State private var map = GlobeMap.empty
    @State private var piles = GlobePiles.empty
    @State private var sheet = GlobeSheet.empty
    /// Where the globe was when a drag began.
    @State private var start: GlobeCamera?
    @State private var hovered: Int64?
    /// The pointer is on the list, which scrolls by itself.
    @State private var isOverList = false
    @State private var isOverShelf = false
    /// The book off its pile.
    @State private var lifted: GlobeBook?
    /// The book just taken here: the globe turns so that it is seen in the hand.
    @State private var taken: Int64?
    @State private var size = CGSize.zero

    private static let zoomStep = 1.6
    private static let panel = 236.0
    /// Room for a book in the hand at the sides of the view.
    private static let clear = 70.0
    /// So near that one book is told from another.
    private static let beside = 0.6

    private var globe: GlobeDesk { model.globe }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                GlobePhotograph(part: .room, camera: globe.camera)
                GlobeStage(scene: scene, camera: globe.camera).allowsHitTesting(false)
                GlobePhotograph(part: .stand, camera: globe.camera)
                hand(size)
                GlobeNames(names: names(in: size)) { choose($0) }
                if globe.atlas.placed == 0, model.countries.progress != nil || model.booksByID.isEmpty { waiting }
            }
            .overlay(alignment: .topLeading) {
                GlobeList { choose($0) } onShow: { flyToMost() }
                    .frame(width: Self.panel)
                    .onHover { isOverList = $0 }
                    .padding(14).padding(.top, RoomStrip<Int, EmptyView>.height - 14)
            }
            .overlay(alignment: .topTrailing) {
                if let book = hovered.flatMap({ model.booksByID[$0] }) {
                    GlobeCard(book: book).padding(14).padding(.top, RoomStrip<Int, EmptyView>.height - 14)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                VStack(alignment: .trailing, spacing: 4) {
                    controls.padding(.trailing, 14)
                    let books = onShelf
                    if !books.isEmpty {
                        GlobeShelf(books: books, choose: show) { read($0) }
                            .onHover { isOverShelf = $0 }
                            .onDisappear { isOverShelf = false }
                            .padding(.leading, Self.panel + 28)
                    }
                }
                .padding(.bottom, 14)
            }
        }
        .clipped()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: scheme) { await paint() }
        .task(id: Pile(stamp: model.globeStamp, placed: globe.atlas.placed, covers: model.covers.traits.count, isMapped: map.isReady, shown: globe.shown)) { pile() }
        .task(id: Covers(placed: globe.atlas.placed, covers: model.covers.traits.count)) { await readCovers() }
        .task(id: Held(book: model.selectedBook?.id, piles: piles.books.count, shown: globe.shown)) { await hold() }
        .onExitCommand { (model.selectedBookIDs, globe.country) = ([], nil) }
        .onDisappear { globe.hold() }
    }

    // MARK: - The hand

    private func hand(_ size: CGSize) -> some View {
        Color.clear
            .background(ScrollWatcher(isOn: !isOverList && !isOverShelf) { move in
                globe.hold()
                switch move {
                case .slide(let offset): globe.camera = globe.camera.turned(by: offset, in: size)
                case .zoom(let factor, _): globe.camera = globe.camera.zoomed(by: factor)
                case .turn: break
                }
            })
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3)
                .onChanged { drag in
                    globe.hold()
                    let from = start ?? globe.camera
                    start = from
                    globe.camera = from.turned(by: drag.translation, in: size)
                }
                .onEnded { _ in start = nil })
            .simultaneousGesture(SpatialTapGesture().onEnded { click(at: $0.location, in: size) })
            .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { open(at: $0.location, in: size) })
            .onContinuousHover { phase in
                let now: Int64? = if case .active(let point) = phase { book(at: point, in: size) } else { nil }
                if now != hovered { point(at: now) }
            }
            .pointerStyle(hovered == nil ? nil : .link)
            .contextMenu { if let book = hovered.flatMap({ model.booksByID[$0] }) { menu(book) } }
            .accessibilityLabel("Globe")
    }

    private func book(at point: CGPoint, in size: CGSize) -> Int64? {
        let shown = globe.shown
        return (piles.books.filter { shown?.contains($0.id) ?? true } + (lifted.map { [$0] } ?? [])).book(at: point, camera: globe.camera, in: size)
    }

    private func click(at point: CGPoint, in size: CGSize) {
        if let book = book(at: point, in: size) {
            (model.selectedBookIDs, taken) = ([book], book)
        } else if let code = globe.camera.place(at: point, in: size).flatMap(map.country(at:)), piles.heights[code] != nil {
            choose(code)
        } else {
            (model.selectedBookIDs, globe.country) = ([], nil)
        }
    }

    private func open(at point: CGPoint, in size: CGSize) {
        if let book = book(at: point, in: size).flatMap({ model.booksByID[$0] }) { read(book) }
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }

    /// The book under the pointer comes a little out of its pile; the one in the hand stays as it is.
    private func point(at id: Int64?) {
        hovered = id
        let book = id.flatMap { id in id == lifted?.id ? nil : piles.books.first { $0.id == id } }
        scene.pull(book, sheet: sheet, colour: colour(of: id ?? 0))
    }

    @ViewBuilder
    private func menu(_ book: Book) -> some View {
        OpenBookButtons(book: book, read: { read(book) })
        AuthorButtons(book: book)
        Divider()
        FilingMenus(books: [book])
    }

    /// The books that stand before the globe: those of the chosen country, or those that are looked for everywhere.
    private var onShelf: [Book] {
        let shown = globe.shown
        let ids = globe.country.map { code in shown.map(ids(of: code).intersection) ?? ids(of: code) } ?? shown ?? []
        return ids.compactMap { model.booksByID[$0] }.sorted { ($0.title, $0.id) < ($1.title, $1.id) }
    }

    /// Takes a book of the shelf off its pile, and turns to it.
    private func show(_ book: Book) {
        (model.selectedBookIDs, taken) = ([book.id], book.id)
        guard let own = piles.books.first(where: { $0.id == book.id }) else { return }
        globe.fly(to: GlobeCamera(place: own.place, near: max(globe.camera.near, Self.beside)), isStill: reducesMotion)
    }

    /// Turns to a country, near enough to see its books.
    private func choose(_ code: String) {
        globe.country = code
        let places = Set(piles.books.lazy.filter { ids(of: code).contains($0.id) }.map(\.place))
        guard let middle = map.spots(of: code).first else { return }
        let breadth = places.map { acos(min(max(simd_dot($0.up, middle.up), -1), 1)) }.max() ?? 0
        globe.fly(to: .over(middle, breadth: 2.4 * breadth + 3 * (piles.heights[code] ?? 0) + 0.14), isStill: reducesMotion)
    }

    /// Turns to where most of the books that are looked for are.
    private func flyToMost() {
        globe.country = nil
        guard let shown = globe.shown, let most = globe.atlas.countries.max(by: { $0.books.intersection(shown).count < $1.books.intersection(shown).count }),
              let middle = map.spots(of: most.id).first else { return }
        globe.fly(to: GlobeCamera(place: middle, near: min(globe.camera.near, 0.35)), isStill: reducesMotion)
    }

    private func ids(of code: String) -> Set<Int64> { globe.atlas.countries.first { $0.id == code }?.books ?? [] }

    // MARK: - Names

    /// The names that can be read without one covering another: the chosen country's first, then those with most books.
    private func names(in size: CGSize) -> [GlobeNames.Name] {
        let shown = globe.shown, chosen = globe.country
        let counted = globe.atlas.countries.map { ($0, shown.map($0.books.intersection)?.count ?? $0.books.count) }
            .filter { $0.1 > 0 }.sorted { ($0.0.id == chosen ? 1 : 0, $0.1) > ($1.0.id == chosen ? 1 : 0, $1.1) }
        var names: [GlobeNames.Name] = [], taken: [CGRect] = []
        let bench = GlobeBench(globe.camera, in: size)
        for (country, count) in counted {
            guard let place = map.spots(of: country.id).first,
                  let point = globe.camera.seen(place.up * (1 + (piles.heights[country.id] ?? 0)), in: size), !bench.covers(point) else { continue }
            let name = GlobeNames.Name(id: country.id, text: country.name, count: count, at: CGPoint(x: point.x, y: point.y - 20), isChosen: country.id == chosen)
            guard !taken.contains(where: name.room.intersects) else { continue }
            names.append(name)
            taken.append(name.room)
        }
        return names
    }

    // MARK: - What is on the globe

    private struct Pile: Equatable { let stamp: GlobeDesk.Stamp, placed: Int, covers: Int, isMapped: Bool, shown: Set<Int64>? }
    private struct Covers: Equatable { let placed: Int, covers: Int }
    private struct Held: Equatable { let book: Int64?, piles: Int, shown: Set<Int64>? }

    private func paint() async {
        if !map.isReady, let countries = Brand.file("GlobeCountries", "json"), let keys = Brand.file("GlobeCountries", "png") {
            map = await Task.detached { GlobeMap(countries: countries, keys: keys) }.value
        }
        guard let file = Brand.file(scheme == .dark ? "GlobeNight" : "GlobeDay", "jpg") else { return }
        let isDark = scheme == .dark
        let picture = await Task.detached { Stage.decoded(file) }.value
        if !Task.isCancelled { scene.paint(picture, isDark: isDark) }
    }

    private func pile() {
        guard map.isReady else { return }
        let countries = Dictionary(globe.atlas.countries.map { ($0.id, $0.books.sorted().compactMap(volume)) }) { first, _ in first }
        piles = GlobePiles(countries: countries, shown: globe.shown, spots: map.spots)
        put()
    }

    private func volume(_ id: Int64) -> GlobePiles.Volume? {
        guard let book = model.booksByID[id] else { return nil }
        let traits = model.covers.traits(for: book), height = traits.height ?? CoverTraits.defaultHeight
        return .init(id: id, width: height * traits.aspect, height: height, thickness: GlobePiles.thickness(pages: book.pages))
    }

    private func colour(of id: Int64) -> RGB { model.booksByID[id].map { model.covers.traits(for: $0).spine } ?? CoverTraits.cloth(seed: id).spine }

    private func put() { scene.put(piles.books, shown: globe.shown, sheet: sheet, colour: colour) }

    private func readCovers() async {
        guard let library = model.library, globe.atlas.placed > 0 else { return }
        model.covers.prepare(model.booksByTitle, library: library)
        let books = globe.atlas.countries.flatMap { $0.books.sorted() }.compactMap { model.booksByID[$0] }
            .filter { model.covers.traits(for: $0).kind != .missing }.map { (id: $0.id, key: $0.key) }
        let made = await Self.sheet(of: books, cell: GlobeSheet.small, library: library)
        guard !Task.isCancelled else { return }
        sheet = made
        put()
    }

    private func hold() async {
        guard let book = model.selectedBook, let own = piles.books.first(where: { $0.id == book.id }), let library = model.library else {
            lifted = nil
            return scene.hold(nil, sheet: .empty, colour: colour(of: 0))
        }
        let top = piles.books.lazy.filter { $0.place == own.place }.map(\.top).max() ?? own.top
        let cover = await Self.sheet(of: [(id: book.id, key: book.key)], cell: GlobeSheet.large, library: library)
        guard !Task.isCancelled else { return }
        let inHand = own.lifted(over: top)
        lifted = inHand
        scene.hold(inHand, sheet: cover, colour: colour(of: book.id))
        point(at: nil)
        if taken == book.id { follow(inHand) }
        taken = nil
    }

    /// Brings the book in the hand into the view, clear of what lies over the globe.
    private func follow(_ book: GlobeBook) {
        let now = globe.goal ?? globe.camera, shelf = onShelf.isEmpty ? 0 : GlobeShelf.height
        let room = CGRect(x: Self.panel + Self.clear, y: Self.clear, width: max(size.width - Self.panel - 2 * Self.clear, 1),
                          height: max(size.height - shelf - 2 * Self.clear, 1))
        let next = now.keeping(book.place.up * (1 + book.top), inside: room, of: size)
        if next != now { globe.fly(to: next, isStill: reducesMotion) }
    }

    /// Made off the main thread; given up when nobody waits for it any more.
    private static func sheet(of books: [(id: Int64, key: String)], cell: (width: Int, height: Int), library: URL) async -> GlobeSheet {
        let work = Task.detached(priority: .userInitiated) { GlobeSheet.make(books, cell: cell, store: CoverStore(library: library)) }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    // MARK: - Around the globe

    private var waiting: some View {
        Group {
            if model.countries.progress != nil {
                ProgressView("Finding where your books were published…").controlSize(.large)
            } else {
                ContentUnavailableView("No Books Yet", systemImage: "globe.europe.africa")
            }
        }
        .padding(24)
        .floating(in: RoundedRectangle(cornerRadius: 16))
    }

    private var controls: some View {
        HStack(spacing: 2) {
            control("Farther", "minus") { globe.camera.zoomed(by: 1 / Self.zoomStep) }
            control("The whole globe", "scope") { GlobeCamera(place: globe.camera.place) }
            control("Nearer", "plus") { globe.camera.zoomed(by: Self.zoomStep) }
        }
        .buttonStyle(.borderless)
        .padding(6)
        .floating()
    }

    private func control(_ name: LocalizedStringKey, _ icon: String, _ next: @escaping () -> GlobeCamera) -> some View {
        Button { globe.fly(to: next(), isStill: reducesMotion) } label: { Image(systemName: icon).frame(width: 22, height: 20) }
            .help(name).accessibilityLabel(name)
    }
}
