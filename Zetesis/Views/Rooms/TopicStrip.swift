import SwiftUI

/// Over the shelves, always there: a label for every topic. One click brings its shelf, and its cart comes from below;
/// a book dropped on a label is filed there. During a search they are the topics that have something of it. All the labels come out for ⌘T, or while a book is held.
struct TopicStrip: View {
    @Environment(LibraryModel.self) private var model
    @State private var task: TopicTask?

    static let height = 46.0
    private static let fade = 28.0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if model.showsAllTopics { all } else { row }
            Button { model.showsAllTopics.toggle() } label: {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(model.showsAllTopics ? 180 : 0))
                    .frame(width: 34, height: Self.height).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // A book held over it brings out the labels that are out of sight.
            .dropDestination(for: String.self) { _, _ in false } isTargeted: { if $0 { model.showsAllTopics = true } }
            .help("All the topics")
            .accessibilityLabel("Topics")
        }
        .background(RoomTrim())
        .overlay(alignment: .bottom) { Divider() }
        .animation(.smooth(duration: 0.25), value: model.showsAllTopics)
        .onExitCommand { model.showsAllTopics = false }
        .sheet(item: $task) { TopicSheet(task: $0) }
    }

    private var all: some View {
        LabelFlow(spacing: 6) { labels }.padding(.horizontal, 14).padding(.vertical, (Self.height - ShelfTag.height) / 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var topics: [String] {
        let names = model.topics.map(\.name)
        return model.isQuerying ? names.filter { model.count(on: .topic($0)) > 0 || place == .topic($0) } : names
    }

    /// The shelf on show. A search from another room looks through all the books.
    private var place: Shelf { model.isQuerying ? model.shelf.searched : model.place(in: .shelves) }

    @ViewBuilder
    private var labels: some View {
        label(.all, String(localized: "All Books"))
        label(.recent, String(localized: "Recent"))
        if model.count(on: .unchecked) > 0 { label(.unchecked, String(localized: "Sorted Automatically")) }
        ForEach(topics, id: \.self) { name in
            TopicLabel(name: name, isChosen: place == .topic(name)) { task = $0 }.id(Shelf.topic(name))
        }
    }

    private var row: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(spacing: 6) { labels }
                .padding(.horizontal, 14)
                .frame(height: Self.height)
            }
            .scrollIndicators(.never)
            .onChange(of: place, initial: true) { old, new in
                withAnimation(old == new ? nil : .smooth(duration: 0.35)) { scroller.scrollTo(new, anchor: .center) }
            }
        }
        // More labels are to be had where they melt away.
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.fade / 2)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.fade)
            }
        }
    }

    private func label(_ shelf: Shelf, _ name: String) -> some View {
        let isChosen = place == shelf
        return Button { model.go(to: shelf) } label: { ShelfTag(name: name, count: model.count(on: shelf), isChosen: isChosen) }
            .buttonStyle(.plain)
            .id(shelf)
    }
}

private struct TopicLabel: View {
    @Environment(LibraryModel.self) private var model
    let name: String
    let isChosen: Bool
    let ask: (TopicTask) -> Void
    @State private var isTargeted = false

    var body: some View {
        let shelf = Shelf.topic(name)
        Button { model.go(to: shelf) } label: {
            ShelfTag(name: Topic.displayName(name), count: model.count(on: shelf), waiting: model.isQuerying ? 0 : model.cart(for: name).count,
                     isChosen: isChosen, isTargeted: isTargeted)
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { items, _ in
            model.showsAllTopics = false
            return model.fileDropped(BookDrag.ids(in: items), under: name)
        } isTargeted: { isTargeted = $0 }
        .contextMenu { TopicMenu(name: name, ask: ask) }
    }
}

/// The paper label of a shelf: its topic, how many books it has, and a small cart when some wait for it.
private struct ShelfTag: View {
    let name: String
    let count: Int
    var waiting = 0
    let isChosen: Bool
    var isTargeted = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false
    static let height = 28.0
    private static let lamplight = Color(.sRGB, red: 0.86, green: 0.79, blue: 0.70)

    private var isBright: Bool { isChosen || isHovered || isTargeted }

    var body: some View {
        HStack(spacing: 7) {
            Text(verbatim: name).font(.system(size: 13, weight: isChosen ? .semibold : .medium)).foregroundStyle(Paper.ink.opacity(0.88))
            Text(count, format: .number).font(.system(size: 11)).monospacedDigit().foregroundStyle(Paper.ink.opacity(0.5))
            if waiting > 0 { CartMark(count: waiting) }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 11)
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: Paper.sheet, startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(isHovered || isChosen ? 0.32 : 0.18), radius: isHovered || isChosen ? 3 : 1, y: 1)
        }
        // The shelf on show has a coloured edge.
        .overlay(alignment: .bottom) { if isChosen { Paper.thread.frame(height: 3).clipShape(RoundedRectangle(cornerRadius: 1.5)) } }
        .overlay { if isTargeted { RoundedRectangle(cornerRadius: 3).strokeBorder(Paper.thread, lineWidth: 2) } }
        .scaleEffect(isTargeted ? 1.06 : 1)
        .opacity(isBright ? 1 : 0.86)
        // Paper in lamplight does not glare.
        .colorMultiply(colorScheme == .dark && !isBright ? Self.lamplight : .white)
        .animation(.snappy(duration: 0.18), value: isBright)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(count.formatted())"))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
