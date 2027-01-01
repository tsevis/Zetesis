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
                    StartPlace(number: place + 1, isNext: place == free.lowerBound, isTargeted: isTargeted)
                        .frame(width: height * Self.aspect, height: height)
                }
            }
            .frame(height: floor, alignment: .bottom)
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { items, _ in
                model.fileDropped(BookDrag.ids(in: items), under: topic)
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

/// The outline of a book that is to come. The next one to be filled calls a little.
private struct StartPlace: View {
    @Environment(\.colorScheme) private var colorScheme
    let number: Int, isNext: Bool, isTargeted: Bool

    var body: some View {
        let ink = isNext || isTargeted ? House.accent : ShelfLook(colorScheme).ink.opacity(0.5)
        RoundedRectangle(cornerRadius: 3)
            .fill(ink.opacity(isTargeted ? 0.22 : 0.07))
            .strokeBorder(ink, style: StrokeStyle(lineWidth: isNext ? 2 : 1.5, dash: [6, 5]))
            .overlay {
                Text(number, format: .number).font(.system(.title, design: .serif).weight(.semibold)).minimumScaleFactor(0.4)
                    .foregroundStyle(ink).padding(2)
            }
            .accessibilityLabel("A place for a book")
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
