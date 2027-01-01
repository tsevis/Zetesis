import SwiftUI

/// The first room: the whole library as one wall of bookshelves that goes on without end. It is moved and brought near
/// like a map; a click goes to a book in the next room.
struct LibraryRoom: View {
    @Environment(LibraryModel.self) private var model
    @Environment(BookJourney.self) private var journey
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    /// Off while the splash screen stands before the room.
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @AppStorage(LibraryStyle.key) private var style = LibraryStyle.national
    @State private var hall: LibraryHall?
    @State private var camera = HallCamera()
    @State private var size = CGSize.zero
    @State private var photograph: HallPhotograph?
    @State private var pictures = BayPictures()
    @State private var place = ShelfPlace()
    /// Where the camera was when a drag began.
    @State private var held: HallCamera?
    @State private var raised: LibraryHall.Place?
    @State private var task: TopicTask?
    @State private var isNamingTopic = false
    @State private var newTopic = ""
    /// The books are put up in front of the person once, when Zetesis opens.
    @State private var filled = LibraryRoom.wasPutUp ? 1.0 : 0
    private static var wasPutUp = false

    /// Seconds the library takes to fill.
    private static let filling = 1.1
    private static let step = 1.6
    private static let going = Animation.smooth(duration: 0.4)
    /// Fine pictures are made once the wall has rested this long.
    private static let rest = Duration.milliseconds(80)

    private struct Plan: Equatable {
        let books: Int, covers: Int, topics: [String]
        /// The topics whose papers stand here; nil when all do.
        let papers: Set<String>?
    }

    /// What has to be drawn: the bays in view, how fine, and in what light.
    private struct Want: Equatable {
        let hall: LibraryHall?, seen: [LibraryHall.Bay], grain: BayPictures.Grain, stamp: Int
    }

    private struct Light: Equatable {
        let style: LibraryStyle, isDark: Bool
    }

    var body: some View {
        GeometryReader { area in
            // There before the wall is, which is built once the room has been measured.
            ZStack { wall }
                .frame(width: area.size.width, height: area.size.height)
                .onChange(of: area.size, initial: true) { settle(in: area.size) }
                .onChange(of: Plan(books: model.booksRevision, covers: model.covers.traits.count, topics: model.topics.map(\.name),
                               papers: model.study.keepsPapersApart ? model.paperShelves : nil)) { rebuild() }
                .onChange(of: camera) { keepPlace(area.frame(in: .global)) }
                .onChange(of: area.frame(in: .global)) { keepPlace(area.frame(in: .global)) }
        }
        .background(Color(.sRGB, red: 0.092, green: 0.093, blue: 0.098))
        .overlay(alignment: .bottomTrailing) { HallControls(near: { zoom(Self.step) }, far: { zoom(1 / Self.step) }, whole: { go(to: whole) }).padding(14) }
        .overlay { if hall?.runs.isEmpty == true { ContentUnavailableView("No Books Here", systemImage: "books.vertical").environment(\.colorScheme, .dark) } }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .task(id: model.booksRevision) {
            if let library = model.library { model.covers.prepare(model.booksByTitle, library: library) }
        }
        .task(id: Light(style: style, isDark: colorScheme == .dark)) { photograph = await .read(style, isDark: colorScheme == .dark) }
        .task(id: want) { await draw() }
        .onChange(of: isEnabled) { fill() }
        .sheet(item: $task) { TopicSheet(task: $0) }
        .alert("New Topic", isPresented: $isNamingTopic) {
            TextField("Topic name", text: $newTopic)
            Button("Create") { model.addTopic(newTopic) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its shelf opens with a cart of books that may belong there.")
        }
    }

    @ViewBuilder
    private var wall: some View {
        if let hall {
            HallView(camera: camera, filled: filled, hall: hall, photograph: photograph, pictures: pictures, away: journey.onTheWay,
                     raised: raised, colour: spine) { run, frame in
                RunView(run: run, frame: frame, size: size, count: hall.counts[run.topic] ?? 0, style: style,
                        point: { if raised != $0 { raised = $0 } }, enter: { enter(run.topic, at: $0) }, ask: { task = $0 })
            }
            .overlay { HallDusk().allowsHitTesting(false) }
            .background(ScrollWatcher { move in
                switch move {
                case .slide(let offset): camera = camera.moved(by: offset)
                case .zoom(let factor, let point): camera = camera.zoomed(by: factor, about: point, in: size)
                case .turn: break
                }
            })
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 4)
                .onChanged { drag in
                    let from = held ?? camera
                    held = from
                    camera = from.moved(by: drag.translation)
                }
                .onEnded { _ in held = nil })
            .contextMenu { Button("New Topic", systemImage: "plus", action: nameTopic) }
            .focusable()
            .focusEffectDisabled()
            .onMoveCommand(perform: walk)
        }
    }

    private var foot: some View {
        FootBar {
            if let book = raised.flatMap({ model.booksByID[$0.id] }) {
                Text(book.title).fontWeight(.semibold).lineLimit(1)
                if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary).lineLimit(1) }
            } else if let progress = model.covers.progress {
                ProgressView().controlSize(.small)
                Text("Preparing covers: \(progress.done) of \(progress.total)").foregroundStyle(.secondary)
            } else {
                Text("Drag to walk along the shelves, pinch or scroll to come nearer, click a book to go to it.")
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            Button("New Topic", systemImage: "plus", action: nameTopic).buttonStyle(.borderless)
        }
    }

    private func nameTopic() {
        newTopic = ""
        isNamingTopic = true
    }

    // MARK: - Where one stands

    private var whole: HallCamera { .framing(hall?.bounds ?? CGRect(x: 0, y: 0, width: HallPlan.bay, height: HallPlan.storey), in: size) }

    private func go(to camera: HallCamera) { withAnimation(reducesMotion ? nil : Self.going) { self.camera = camera } }

    /// The keys have no point under them: they go nearer to the books that are nearest, and not to an empty shelf.
    private func zoom(_ factor: Double) {
        let still = camera.zoomed(by: factor, about: CGPoint(x: size.width / 2, y: size.height / 2), in: size)
        let books = factor > 1 ? hall?.books(nearest: camera.middle) : nil
        go(to: books.map { still.turned(to: $0, by: 1 - camera.scale / still.scale) } ?? still)
    }

    /// The arrow keys: a bay to the side, a storey up or down.
    private func walk(_ direction: MoveCommandDirection) {
        let (across, down) = switch direction {
        case .left: (-HallPlan.bay, 0.0)
        case .right: (HallPlan.bay, 0.0)
        case .up: (0.0, -HallPlan.storey)
        case .down: (0.0, HallPlan.storey)
        @unknown default: (0.0, 0.0)
        }
        go(to: HallCamera(middle: CGPoint(x: camera.middle.x + across, y: camera.middle.y + down), scale: camera.scale))
    }

    /// For those who come from the shelves: where each book stands in the window.
    private func keepPlace(_ area: CGRect) {
        guard hall != nil else { return }
        let corner = camera.seen(CGPoint.zero, in: size)
        place.frame = CGRect(origin: CGPoint(x: area.minX + corner.x, y: area.minY + corner.y), size: .zero)
        place.scale = camera.scale
        journey.camera = camera
    }

    // MARK: - The books

    /// The whole library is shown until the person moves; who comes back stands where they stood.
    private func settle(in now: CGSize) {
        guard now.width > 0, now.height > 0 else { return }
        let stood = hall == nil ? journey.camera : camera == whole ? nil : camera
        size = now
        let made = build(in: now)
        camera = stood ?? .framing(made.bounds, in: now)
    }

    private func rebuild() {
        guard hall != nil else { return }
        let wasWhole = camera == whole
        let made = build(in: size)
        if wasWhole { camera = .framing(made.bounds, in: size) }
    }

    @discardableResult
    private func build(in size: CGSize) -> LibraryHall {
        let books = Dictionary(grouping: model.booksByTitle.filter(model.isShelved), by: \.topic)
        let topics = model.topics.map { topic in
            LibraryHall.Topic(name: topic.name, volumes: (books[topic.name] ?? []).map {
                .init(id: $0.id, width: ShelfPlan.thickness(of: $0), height: model.covers.traits(for: $0).height ?? CoverTraits.defaultHeight)
            })
        }
        let made = LibraryHall(topics, in: size)
        hall = made
        let stands = made.bays.flatMap(\.books).map { ($0.id, BookJourney.Stand(frame: $0.frame, isCover: false)) }
        journey.places[.library] = .init(stands: Dictionary(stands) { first, _ in first }, corner: place)
        return made
    }

    private func spine(_ book: Int64) -> RGB? { model.booksByID[book].map { model.covers.traits(for: $0).spine } }

    private var want: Want {
        let window = CGRect(origin: .zero, size: size)
        var hasher = Hasher()
        hasher.combine(style)
        hasher.combine(colorScheme == .dark)
        hasher.combine(model.covers.traits.count)
        hasher.combine(photograph?.shade == nil)
        return Want(hall: hall, seen: (hall?.bays ?? []).filter { camera.seen($0.frame, in: size).intersects(window) },
                    grain: .needed(camera.scale * displayScale), stamp: hasher.finalize())
    }

    private func draw() async {
        let want = want
        guard let hall = want.hall, let photograph else { return }
        if pictures.count > 0 { try? await Task.sleep(for: Self.rest) }
        guard !Task.isCancelled else { return }
        await pictures.make(hall, seen: want.seen, grain: want.grain, stamp: want.stamp, shade: photograph.shade) { place, grain in
            model.booksByID[place.id].map { book in
                BookArt(book: book, traits: model.covers.traits(for: book), picture: grain == .far ? nil : model.covers.cached(book.key, .tile))
            }
        }
        if !Task.isCancelled { fill() }
    }

    /// The books come to their shelves, once somebody can see them come.
    private func fill() {
        guard isEnabled, filled == 0, pictures.count > 0 else { return }
        Self.wasPutUp = true
        withAnimation(reducesMotion ? nil : .easeInOut(duration: Self.filling)) { filled = 1 }
    }

    private func enter(_ topic: String, at book: Int64?) {
        journey.wanted = book
        model.go(to: .topic(topic))
    }
}

/// Nearer, farther, and the whole library again.
private struct HallControls: View {
    let near: () -> Void, far: () -> Void, whole: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button("Farther", systemImage: "minus", action: far).keyboardShortcut("-")
            Button("Nearer", systemImage: "plus", action: near).keyboardShortcut("+")
            Button("The Whole Library", systemImage: "arrow.up.left.and.arrow.down.right", action: whole).keyboardShortcut("0")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .controlSize(.large)
        .padding(.horizontal, 10)
        .frame(height: 34)
        .floating()
    }
}

/// The light is on the shelves: towards the window's edges it falls off.
private struct HallDusk: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { area in
            let reach = hypot(area.size.width, area.size.height) / 2
            RadialGradient(colors: [.clear, .black.opacity(colorScheme == .dark ? 0.55 : 0.28)], center: .center, startRadius: reach * 0.55, endRadius: reach * 1.05)
        }
        .accessibilityHidden(true)
    }
}
