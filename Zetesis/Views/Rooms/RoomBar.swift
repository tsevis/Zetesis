import SwiftUI

extension Room {
    var title: LocalizedStringKey {
        switch self {
        case .library: "Library"
        case .shelves: "Shelves"
        case .study: "Papers"
        case .window: "Shop Window"
        case .galaxy: "Round Table"
        case .sorting: "Sorting"
        case .globe: "Globe"
        }
    }

    var symbol: String {
        switch self {
        case .library: "building.columns"
        case .shelves: "books.vertical"
        case .study: "doc.richtext"
        case .window: "storefront"
        case .galaxy: "circle.hexagongrid"
        case .sorting: "tray.2"
        case .globe: "globe.europe.africa"
        }
    }

    var hint: LocalizedStringKey {
        switch self {
        case .library: "The whole library at once, a bookcase for every topic"
        case .shelves: "All your books, by topic"
        case .study: "Your papers as courses: what to read first, and what comes next"
        case .window: "Books you do not have: those your books cite, and free ones"
        case .galaxy: "One book in the middle and round it those that have to do with it; or the whole library as a galaxy"
        case .sorting: "Books that wait for your word: which topic, and which copy to keep"
        case .globe: "Your books on the countries that published them, by language and by author too"
        }
    }

    /// ⌘1 is the first room.
    var key: KeyEquivalent { KeyEquivalent(Character("\(rawValue + 1)")) }
}

/// The rooms in one row, always there: the only way about that the window needs.
struct RoomBar: View {
    let room: Room
    /// Something waits for the person in the room where books are sorted.
    let isWaiting: Bool
    /// In a narrow window only the room on screen is named.
    let isNarrow: Bool
    let enter: (Room) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Room.allCases) { item in
                Button { enter(item) } label: { label(item) }
                    .buttonStyle(.plain)
                    .help(item.hint)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(item == room ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        // Only the mark moves. Were the names to move with it, the bar of the window would be laid out anew for seconds.
        .backgroundPreferenceValue(Here.self) { here in
            GeometryReader { bar in
                if let place = here.map({ bar[$0] }) {
                    Capsule().fill(.primary.opacity(0.09))
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                        .animation(.easeOut(duration: 0.22), value: room)
                }
            }
        }
    }

    private func label(_ item: Room) -> some View {
        let isHere = item == room
        return HStack(spacing: 6) {
            Image(systemName: item.symbol)
                .font(.system(size: 13))
                .overlay(alignment: .topTrailing) {
                    if item == .sorting && isWaiting { Circle().fill(House.accent).frame(width: 5, height: 5).offset(x: 4, y: -2) }
                }
            if isHere || !isNarrow { Text(item.title).font(.system(size: 13, weight: isHere ? .semibold : .regular)).fixedSize() }
        }
        .foregroundStyle(.primary.opacity(isHere ? 1 : 0.62))
        .padding(.horizontal, 11)
        .frame(height: 26)
        .anchorPreference(key: Here.self, value: .bounds) { isHere ? $0 : nil }
        .contentShape(Capsule())
    }

    /// Where the name of the room on screen stands.
    private struct Here: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
    }
}

/// Where in the room one stands. On the shelves it goes back to the whole library; in the shop window it chooses the topic.
struct PlacePlate: View {
    @Environment(LibraryModel.self) private var model
    /// How wide the window is: a long name gives way before the search field does.
    let window: Double
    private static let widths = 124.0...260.0
    /// What the rest of the bar takes in a narrow window.
    private static let others = 878.0

    private var widest: Double { min(max(window - Self.others, Self.widths.lowerBound), Self.widths.upperBound) }

    var body: some View {
        if model.engine != nil, model.room == .shelves, !model.isQuerying {
            Button { model.enter(.library) } label: { plate("chevron.backward", isBefore: true) }
                .buttonStyle(.plain)
                .help("Back to the whole library")
        } else if model.engine != nil, model.shelf == .window {
            Menu {
                Button("Topic of the Week") { choose(nil) }
                Divider()
                ForEach(model.windowTopics, id: \.name) { topic in
                    Button(Topic.displayName(topic.name)) { choose(topic.name) }
                }
            } label: {
                plate("chevron.down", isBefore: false)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .help("Choose a topic")
        } else {
            plate(nil, isBefore: false)
        }
    }

    private func plate(_ arrow: String?, isBefore: Bool) -> some View {
        HStack(spacing: 7) {
            if let arrow, isBefore { mark(arrow) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text(model.shelfTitle).font(.headline).lineLimit(1).truncationMode(.tail)
                    if let arrow, !isBefore { mark(arrow) }
                }
                Text(model.resultsSubtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).monospacedDigit()
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: widest, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func mark(_ arrow: String) -> some View {
        Image(systemName: arrow).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
    }

    private func choose(_ topic: String?) {
        model.window.topic = topic
        model.window.chosen = nil
    }
}

/// ⌘1–⌘7 for the rooms, and the keys for the topics.
struct RoomCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let model: LibraryModel

    var body: some Commands {
        // What changes only how the shelves look waits until they are on screen.
        let hasShelves = model.room == .shelves && !model.isCovered
        CommandMenu("Go") {
            ForEach(Room.allCases) { room in
                Button(room.title) {
                    show()
                    model.enter(room)
                }
                .keyboardShortcut(room.key)
                .disabled(model.library == nil)
            }
            Divider()
            Button("Search the Library") {
                show()
                model.isSearchCalled = true
            }
            .keyboardShortcut("f")
            .disabled(model.library == nil)
            Divider()
            Button("Topics") { model.showsAllTopics.toggle() }.keyboardShortcut("t").disabled(!hasShelves)
            Button("Next Topic") { model.walk(by: 1) }.keyboardShortcut("]").disabled(!hasShelves)
            Button("Previous Topic") { model.walk(by: -1) }.keyboardShortcut("[").disabled(!hasShelves)
            Divider()
            ForEach(Arrangement.allCases) { arrangement in
                Button(arrangement.title) { model.arrange(by: arrangement) }.disabled(model.arrangement == arrangement || model.engine == nil || model.isCovered)
            }
            Divider()
            Button(model.listsBooks ? "Books on the Shelves" : "Books as a List") { model.listsBooks.toggle() }
                .keyboardShortcut("l").disabled(!hasShelves || model.isQuerying)
            Divider()
            Button(model.privacy.isOpen ? "Lock the Private Collection" : "Private Collection…") {
                openWindow(id: "main")
                if model.privacy.isOpen { model.lockPrivate() } else { model.showPrivate() }
            }
            .keyboardShortcut("l", modifiers: [.command, .shift]).disabled(model.library == nil)
        }
    }

    /// The rooms come forward: out of a closed window, from behind a reader, from under Settings or the guide.
    private func show() {
        openWindow(id: "main")
        model.uncover()
    }
}
