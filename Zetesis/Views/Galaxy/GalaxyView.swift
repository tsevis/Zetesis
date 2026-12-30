import SwiftUI
import simd

/// The library as a galaxy: every book a star, standing by what it says, with the ties between books.
struct GalaxyView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var camera = SkyCamera()
    /// Where the camera was when a drag began.
    @State private var held: SkyCamera?
    @State private var hovered: Int?
    @AppStorage(GalaxyChoice.bonds) private var bonds = GalaxyChoice.firstBonds
    @AppStorage(GalaxyChoice.clouds) private var showsClouds = true
    @AppStorage(GalaxyChoice.deep) private var isDeep = false
    /// The covers at hand for the stars in view, by star.
    @State private var pictures: [Int: CGImage] = [:]
    /// The sky on its way between flat and deep.
    @State private var leaning: Task<Void, Never>?

    /// How near the pointer must be to a star, in points of the view.
    private static let reach: CGFloat = 9
    private static let zoomStep: CGFloat = 1.6
    /// Steps and the time of each, as the sky leans back or lies flat.
    private static let leanSteps = 26
    private static let leanStep = Duration.milliseconds(16)
    /// Covers are read once the sky has rested this long, this many at a time.
    private static let rest = Duration.milliseconds(90)
    private static let shownAtOnce = 24

    private var sky: Sky { model.galaxy.sky }
    private var chosen: Int? { model.selectedBook.flatMap { sky.places[$0.id] } }
    private var shown: Set<Bond> { GalaxyChoice.bonds(in: bonds) }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                SkyBackdrop(camera: camera).allowsHitTesting(false)
                canvas(size)
                if sky.stars.isEmpty { waiting }
            }
            .overlay(alignment: .topLeading) {
                if let star = hovered ?? chosen, sky.stars.indices.contains(star) {
                    StarCard(sky: sky, star: star, book: model.booksByID[sky.stars[star].book]).padding(14).padding(.top, RoomStrip<Int, EmptyView>.height - 6)
                }
            }
            .overlay(alignment: .bottomLeading) {
                GalaxyLegend(sky: sky, hasMeaning: model.galaxy.hasMeaning, bonds: $bonds, showsClouds: $showsClouds).padding(14)
            }
            .overlay(alignment: .bottomTrailing) { controls(size).padding(14) }
            // A new sky is shown whole.
            .onChange(of: sky.stars.count, initial: true) { camera = whole(in: size) }
            // And stays whole as the window changes, until the person moves it.
            .onChange(of: size) { before, now in
                if camera == whole(in: before) { camera = whole(in: now) }
            }
            .onChange(of: isDeep) { lean() }
            .task(id: Want(stars: SkyCovers.wanted(in: sky, camera: camera, size: size), isFine: isFine(in: size))) {
                await showCovers(in: size)
            }
        }
        .background(SkyPainter.space)
        .environment(\.colorScheme, .dark)
        .task(id: stamp) { make() }
        .onExitCommand { model.selectedBookIDs = [] }
    }

    private func canvas(_ size: CGSize) -> some View {
        let found = model.isQuerying ? Set(model.pagesFound.keys) : nil
        let (books, pictures) = (model.booksByID, pictures)
        // The pointer may rest on a star of the sky before this one, which had more of them.
        let pointed = hovered.flatMap { sky.stars.indices.contains($0) ? $0 : nil }
        return Canvas { context, size in
            SkyPainter(sky: sky, camera: camera, shown: shown, showsClouds: showsClouds, focus: pointed ?? chosen,
                       chosen: chosen, found: found, pictures: pictures) { books[$0]?.title ?? "" }
                .draw(&context, size: size)
        }
        .background(ScrollWatcher { move in
            switch move {
            case .slide(let offset): camera = camera.moved(by: offset, in: size)
            case .zoom(let factor, let point): camera = camera.zoomed(by: Float(factor), about: point, in: size)
            case .turn(let angle): if isDeep { camera = camera.turned(by: Float(angle)) }
            }
        })
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 3)
            .onChanged { drag in
                let from = held ?? camera
                held = from
                // The deep sky is turned by a drag, and moved by one with Option held.
                let turns = isDeep && !NSEvent.modifierFlags.contains(.option)
                camera = turns ? from.orbited(by: drag.translation) : from.moved(by: drag.translation, in: size)
            }
            .onEnded { _ in held = nil })
        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
            model.selectedBookIDs = star(at: tap.location, in: size).map { [sky.stars[$0].book] } ?? []
        })
        .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { tap in
            guard let star = star(at: tap.location, in: size), let book = model.booksByID[sky.stars[star].book] else { return }
            openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
        })
        .onContinuousHover { phase in
            let now: Int? = if case .active(let point) = phase { star(at: point, in: size) } else { nil }
            if now != hovered { hovered = now }
        }
        .accessibilityElement()
        .accessibilityLabel("Galaxy")
        .accessibilityValue(Text(verbatim: model.selectedBookIDs.first.flatMap { model.booksByID[$0]?.title } ?? ""))
    }

    private func whole(in size: CGSize) -> SkyCamera {
        var whole = SkyCamera.framing(sky.stars.map(\.at), in: size)
        whole.tilt = isDeep ? SkyCamera.leaning : 0
        return whole
    }

    private func star(at point: CGPoint, in size: CGSize) -> Int? {
        let cover = SkyCovers.height(for: camera, in: size, among: sky.stars.count)
        return sky.star(at: point, camera: camera, in: size, within: SkyCovers.showing(cover) > 0.5 ? cover * 0.45 : Self.reach)
    }

    // MARK: - Flat and deep

    /// The sky leans back to show its depth, or lies flat again with its top up, in a few steps.
    private func lean() {
        leaning?.cancel()
        let from = camera
        let tilt = isDeep ? SkyCamera.leaning : 0
        let turn = isDeep ? from.turn : from.turn - from.turn.remainder(dividingBy: 2 * .pi)
        leaning = Task {
            for step in 1...Self.leanSteps {
                try? await Task.sleep(for: Self.leanStep)
                guard !Task.isCancelled else { return }
                let done = Float(step) / Float(Self.leanSteps)
                let eased = done * done * (3 - 2 * done)
                camera.tilt = from.tilt + (tilt - from.tilt) * eased
                camera.turn = from.turn + (turn - from.turn) * eased
            }
        }
    }

    // MARK: - Covers

    /// The covers a view needs: of which stars, and whether the small pictures will do.
    private struct Want: Equatable {
        let stars: [Int]
        let isFine: Bool
    }

    private func isFine(in size: CGSize) -> Bool { SkyCovers.height(for: camera, in: size, among: sky.stars.count) > SkyCovers.fine }

    /// Shows at once the covers already at hand; the others are read when the sky rests, nearest the
    /// middle of the view first.
    private func showCovers(in size: CGSize) async {
        let sky = sky  // as it is now: a smaller one may take its place while the covers are read
        let wanted = SkyCovers.wanted(in: sky, camera: camera, size: size)
        let fine = Set(isFine(in: size) ? wanted.prefix(SkyCovers.mostFine) : [])
        func side(of star: Int) -> CoverDesk.Size { fine.contains(star) ? .full : .tile }
        func key(of star: Int) -> String? { model.booksByID[sky.stars[star].book]?.key }
        let kept = Set(wanted)
        var found = pictures.filter { kept.contains($0.key) }
        for star in wanted { if let picture = key(of: star).flatMap({ model.covers.cached($0, side(of: star)) }) { found[star] = picture } }
        pictures = found
        try? await Task.sleep(for: Self.rest)
        let missing = wanted.filter { star in key(of: star).map { model.covers.cached($0, side(of: star)) == nil } ?? false }
        for start in stride(from: 0, to: missing.count, by: Self.shownAtOnce) {
            guard !Task.isCancelled else { return }
            let some = missing[start..<min(start + Self.shownAtOnce, missing.count)]
            let read: [(star: Int, picture: Task<CGImage?, Never>)] = some.compactMap { star in
                guard let key = key(of: star) else { return nil }
                let side = side(of: star), covers = model.covers
                return (star, Task { await covers.picture(key, side) })
            }
            for (star, picture) in read { if let picture = await picture.value { found[star] = picture } }
            if !Task.isCancelled { pictures = found }
        }
    }

    private var waiting: some View {
        Group {
            if model.galaxy.isMaking || model.booksByID.count > 0 {
                ProgressView("Drawing the sky…").controlSize(.large)
            } else {
                ContentUnavailableView("No Books Yet", systemImage: "moon.stars")
            }
        }
        .foregroundStyle(.white)
    }

    private func controls(_ size: CGSize) -> some View {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        return HStack(spacing: 2) {
            Picker("Flat or deep", selection: $isDeep) {
                Text(verbatim: "2D").tag(false)
                Text(verbatim: "3D").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .help("The sky flat, or deep. Drag the deep sky to turn it; hold Option and drag to move it.")
            .padding(.trailing, 4)
            Button { camera = camera.zoomed(by: Float(1 / Self.zoomStep), about: middle, in: size) } label: {
                Image(systemName: "minus").frame(width: 22, height: 20)
            }
            .help("Farther")
            Button { camera = whole(in: size) } label: { Image(systemName: "scope").frame(width: 22, height: 20) }
                .help("The whole sky")
            Button { camera = camera.zoomed(by: Float(Self.zoomStep), about: middle, in: size) } label: {
                Image(systemName: "plus").frame(width: 22, height: 20)
            }
            .help("Nearer")
        }
        .buttonStyle(.borderless)
        .padding(6)
        .floating()
    }

    // MARK: - Making the sky

    private var stamp: GalaxyDesk.Stamp? {
        model.library.map { GalaxyDesk.Stamp(library: $0, books: model.booksRevision, report: model.reportDesk.revision) }
    }

    private func make() {
        guard let stamp, !model.booksByID.isEmpty else { return }
        model.covers.prepare(model.booksByTitle, library: stamp.library)
        model.galaxy.make(for: stamp, books: Array(model.booksByID.values), topics: model.topics.map(\.name),
                          report: model.shownReport)
    }
}

/// What the person chose to see in the sky, kept for the next time.
enum GalaxyChoice {
    static let bonds = "galaxyBonds"
    static let clouds = "galaxyClouds"
    static let deep = "galaxyDeep"
    static let firstBonds = text(of: [.meaning, .author, .cites, .copies])

    static func bonds(in text: String) -> Set<Bond> { Set(text.split(separator: ",").compactMap { Bond(rawValue: String($0)) }) }

    static func text(of bonds: Set<Bond>) -> String { Bond.allCases.filter(bonds.contains).map(\.rawValue).joined(separator: ",") }
}
