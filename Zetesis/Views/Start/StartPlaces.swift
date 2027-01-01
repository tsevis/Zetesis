import SwiftUI

/// On the first shelf of a new topic: a place for each of the books it waits for, and its sign.
struct StartPlaces: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    let zoom: ShelfZoom
    /// The shelf with the books that stand here already.
    let filled: ShelfRow?
    /// From side to side, with the margins.
    let width: Double
    @State private var isTargeted = false
    /// The place whose window of books is open.
    @State private var choosing: Int?
    @Environment(BookFlights.self) private var flights: BookFlights?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// A cover's width to its height, for a book nobody has chosen yet.
    private static let aspect = 0.7
    private static let besideSign = 30.0
    /// Under the first shelf it hangs high, where a low window still shows it.
    private static let underShelf = 12.0

    private var isWall: Bool { zoom.level == .wall }
    private var floor: Double { ShelfRowView.headroom(zoom.level) + zoom.rowHeight }
    private var height: Double { isWall ? zoom.rowHeight : CoverTraits.defaultHeight * zoom.scale }
    private var gap: Double { isWall ? 4 : 14 }
    private var free: Range<Int> { min(model.count(inTopic: topic), TopicStart.enough)..<TopicStart.enough }
    private var start: Double { filled?.slots.last.map { $0.x + $0.item.width + gap } ?? 0 }
    private var end: Double { start + Double(free.count) * (height * Self.aspect + gap) }

    var body: some View {
        // Beside the places where there is room for it, or else on the shelf under them.
        let isBeside = width - 2 * ShelfView.margin - end > StartSign.width + Self.besideSign && zoom.rowHeight > StartSign.height
        ZStack(alignment: .topLeading) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(free, id: \.self) { place in
                    StartPlace(topic: topic, number: place + 1, isNext: place == free.lowerBound, isTargeted: isTargeted,
                               isOpen: Binding { choosing == place } set: { choosing = $0 ? place : nil }) { books, from in
                        choosing = nil
                        model.putUp(books, on: topic, by: reducesMotion ? nil : flights, from: from)
                    }
                    .frame(width: height * Self.aspect, height: height)
                }
            }
            .frame(height: floor, alignment: .bottom)
            .contentShape(Rectangle())
            .dropDestination(for: ShelfDrop.self) { items, _ in
                let files = items.compactMap { if case .file(let url) = $0 { url } else { nil } }
                let books = items.compactMap { if case .book(let text) = $0 { text } else { nil } }
                return files.isEmpty ? model.fileDropped(BookDrag.ids(in: books), under: topic) : model.takeIn(files, for: topic)
            } isTargeted: { isTargeted = $0 }
            .offset(x: ShelfView.margin + start)
            StartSign(topic: topic)
                .frame(height: isBeside ? floor : StartSign.height, alignment: .bottom)
                .offset(x: ShelfView.margin + (isBeside ? end + Self.besideSign : 0),
                        y: isBeside ? 0 : floor + ShelfRowView.footroom(zoom.level) + Self.underShelf)
                .allowsHitTesting(false)
        }
        .padding(.top, ShelfView.padding)
    }
}

/// The outline of a book that is to come. The next one to be filled calls a little; a click on any opens the library to
/// choose books from.
private struct StartPlace: View {
    @Environment(\.colorScheme) private var colorScheme
    let topic: String
    let number: Int, isNext: Bool, isTargeted: Bool
    @Binding var isOpen: Bool
    /// The books that were chosen, and where this place is in the window.
    let chosen: ([Book], CGRect) -> Void
    @State private var isHovered = false
    @State private var frame = CGRect.zero

    /// Lower than this there is room for the number alone.
    private static let roomy = 70.0
    /// The books come down to the shelf from so far above this place.
    private static let above = 90.0

    var body: some View {
        let calls = isNext || isTargeted || isHovered || isOpen
        let ink = calls ? House.accent : ShelfLook(colorScheme).ink.opacity(0.5)
        Button { isOpen = true } label: {
            RoundedRectangle(cornerRadius: 3)
                .fill(ink.opacity(isTargeted || isHovered || isOpen ? 0.22 : 0.07))
                .strokeBorder(ink, style: StrokeStyle(lineWidth: calls ? 2 : 1.5, dash: [6, 5]))
                .overlay {
                    VStack(spacing: 6) {
                        Text(number, format: .number).font(.system(.title, design: .serif).weight(.semibold)).minimumScaleFactor(0.4)
                        if frame.height > Self.roomy { Image(systemName: "magnifyingglass").font(.callout.weight(.semibold)) }
                    }
                    .foregroundStyle(ink).padding(2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.18), value: isHovered)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .help("Choose books from your library")
        .accessibilityLabel("Choose books from your library")
        .finder(isOpen: $isOpen, topic: topic, edge: .bottom) { chosen($0, frame.offsetBy(dx: 0, dy: -Self.above)) }
    }
}

/// The sign of a new shelf: its name, a lamp for each book it waits for, and what to do next. With the third it lights up.
struct StartSign: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let topic: String

    static let width = 300.0, height = 104.0
    private static let lamp = 9.0
    private static let light = Color(.sRGB, red: 1, green: 0.78, blue: 0.34)

    var body: some View {
        let count = model.count(inTopic: topic), isLit = model.starts.lit == topic
        VStack(alignment: .leading, spacing: 7) {
            Text(verbatim: Topic.displayName(topic)).font(.system(.title3, design: .serif).weight(.semibold)).lineLimit(1)
            HStack(spacing: 6) {
                ForEach(0..<TopicStart.enough, id: \.self) { n in
                    Circle().fill(n < count ? AnyShapeStyle(Self.light) : AnyShapeStyle(.black.opacity(0.14)))
                        .strokeBorder(.black.opacity(0.25), lineWidth: 0.5)
                        .frame(width: Self.lamp, height: Self.lamp)
                        .shadow(color: n < count ? Self.light : .clear, radius: 4)
                }
            }
            .accessibilityHidden(true)
            Text(sentence(count)).font(.callout).lineLimit(2, reservesSpace: true).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(House.ink)
        .padding(.horizontal, 14)
        .frame(width: Self.width, height: Self.height, alignment: .leading)
        .background { Canvas { context, size in NamePlate.draw(in: context, over: CGRect(origin: .zero, size: size)) } }
        // One shade for the whole sign, and none for its letters.
        .compositingGroup()
        .shadow(color: isLit ? Self.light.opacity(0.9) : .black.opacity(0.25), radius: isLit ? 26 : 4, y: isLit ? 0 : 2)
        .scaleEffect(isLit && !reducesMotion ? 1.04 : 1, anchor: .bottom)
        .animation(reducesMotion ? nil : .spring(duration: 0.6, bounce: 0.35), value: isLit)
        .animation(.easeOut(duration: 0.4), value: count)
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ count: Int) -> LocalizedStringKey {
        switch TopicStart.enough - count {
        case ...0: "That is it! The cart now brings books like these."
        case 1: "One more, and it knows what it is about."
        case 2: "A good start. Two more."
        default: "Put three books here, and the shelf will know what it is about."
        }
    }
}

extension View {
    /// Lights the sign when the topic on the shelves gets its third book.
    func lightsSign(of topic: String?) -> some View { modifier(SignLighting(topic: topic)) }
}

private struct SignLighting: ViewModifier {
    @Environment(LibraryModel.self) private var model
    let topic: String?

    private struct Stand: Equatable { let topic: String?, count: Int }

    func body(content: Content) -> some View {
        content.onChange(of: Stand(topic: topic, count: topic.map(model.count(inTopic:)) ?? 0)) { old, new in
            guard let topic, old.topic == topic, old.count < TopicStart.enough, new.count >= TopicStart.enough else { return }
            Task { await model.starts.light(topic) }
        }
    }
}
