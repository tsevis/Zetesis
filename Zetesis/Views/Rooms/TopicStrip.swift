import SwiftUI

/// Over the shelves, always there: a label for every topic, or for every language. One click brings its shelf, and its cart comes from below;
/// a book dropped on a label is filed there. During a search they are the topics that have something of it. All the labels come out for ⌘T, or while a book is held.
struct TopicStrip: View {
    @Environment(LibraryModel.self) private var model
    @State private var task: TopicTask?

    static let height = 46.0
    private static let fade = 28.0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ArrangementMenu().frame(height: Self.height).padding(.leading, 14)
            if model.showsAllTopics { all } else { row }
            Button { model.showsAllTopics.toggle() } label: {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(model.showsAllTopics ? 180 : 0))
                    .frame(width: 34, height: Self.height).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // A book held over it brings out the labels that are out of sight.
            .dropDestination(for: String.self) { _, _ in false } isTargeted: { if $0 { (model.showsAllTopics, model.isFiling) = (true, true) } }
            .help(isByLanguage ? "All the languages" : "All the topics")
            .accessibilityLabel(isByLanguage ? "Languages" : "Topics")
        }
        .background(RoomTrim())
        .overlay(alignment: .bottom) { Divider() }
        .animation(.smooth(duration: 0.2), value: model.showsAllTopics)
        .onExitCommand { model.showsAllTopics = false }
        .sheet(item: $task) { TopicSheet(task: $0) }
    }

    private var all: some View {
        LabelFlow(spacing: 6) { labels }.padding(.horizontal, 14).padding(.vertical, (Self.height - ShelfTag.height) / 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isByLanguage: Bool { model.arrangement == .language }

    private var topics: [String] { model.topics.map(\.name) }

    /// The shelf on show. A search from another room looks through all the books.
    private var place: Shelf { model.isQuerying ? model.shelf.searched : model.place(in: .shelves) }

    @ViewBuilder
    private var labels: some View {
        label(.all, String(localized: "All Books"))
        label(.recent, String(localized: "Recent"))
        if model.count(on: .unchecked) > 0 { label(.unchecked, String(localized: "Sorted Automatically")) }
        if !model.privateIDs.isEmpty { label(.privateBooks, String(localized: "Private Collection")) }
        switch place {
        case .author, .country: label(place, model.shelfTitle)
        default: EmptyView()
        }
        if isByLanguage { languageLabels }
        // A book that is held can be dropped on a topic, too, where the labels are languages.
        if isByLanguage, model.isFiling { Divider().frame(height: ShelfTag.height) }
        if !isByLanguage || model.isFiling { topicLabels }
    }

    @ViewBuilder
    private var languageLabels: some View {
        let counts = model.countsByLanguage
        ForEach(model.languageCodes.filter { model.isFiling || counts[$0] != nil || place == .language($0) }, id: \.self) { code in
            LanguageLabel(code: code, count: counts[code] ?? 0, isChosen: place == .language(code)).id(Shelf.language(code))
        }
        if let progress = model.languages.progress {
            Text("Recognising languages: \(progress.done) of \(progress.total)")
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).fixedSize().frame(height: ShelfTag.height)
        }
    }

    @ViewBuilder
    private var topicLabels: some View {
        // Counted once for all the labels.
        let counts = model.countsByTopic
        ForEach(model.isQuerying ? topics.filter { counts[$0] != nil || place == .topic($0) } : topics, id: \.self) { name in
            TopicLabel(name: name, count: counts[name] ?? 0, isChosen: place == .topic(name)) { task = $0 }.id(Shelf.topic(name))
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
                withAnimation(old == new ? nil : .smooth(duration: 0.25)) { scroller.scrollTo(new, anchor: .center) }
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

/// Before the labels: whether the books stand by topic or by language.
private struct ArrangementMenu: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Menu {
            ArrangementPicker().pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Text(model.arrangement == .topic ? "Topics" : "Languages").font(.system(size: 13, weight: .medium)).fixedSize()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Stand the books by topic or by language")
        .accessibilityLabel(model.arrangement.title)
    }
}

struct ArrangementPicker: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        Picker("Arrangement", selection: Binding { model.arrangement } set: { model.arrange(by: $0) }) {
            ForEach(Arrangement.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
        }
    }
}

extension Arrangement {
    var title: LocalizedStringKey {
        switch self {
        case .topic: "Books by Topic"
        case .language: "Books by Language"
        }
    }

    var symbol: String {
        switch self {
        case .topic: "tag"
        case .language: "globe"
        }
    }
}

private struct LanguageLabel: View {
    @Environment(LibraryModel.self) private var model
    let code: String
    let count: Int
    let isChosen: Bool
    @State private var isTargeted = false

    var body: some View {
        Button { model.go(to: .language(code)) } label: {
            ShelfTag(name: BookFact.language.name(of: code), count: count, isChosen: isChosen, isTargeted: isTargeted)
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { items, _ in
            model.showsAllTopics = false
            return model.languageDropped(BookDrag.ids(in: items), under: code)
        } isTargeted: { isTargeted = $0 }
    }
}

private struct TopicLabel: View {
    @Environment(LibraryModel.self) private var model
    let name: String
    let count: Int
    let isChosen: Bool
    let ask: (TopicTask) -> Void
    @State private var isTargeted = false

    var body: some View {
        let shelf = Shelf.topic(name)
        Button { model.go(to: shelf) } label: {
            ShelfTag(name: Topic.displayName(name), count: count, waiting: model.isQuerying ? 0 : model.cart(for: name).count,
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
    /// The paper in a dark window: graphite, a little lighter for the shelf on show.
    private static let graphite = (still: Color(white: 0.17), bright: Color(white: 0.27))

    private var isBright: Bool { isChosen || isHovered || isTargeted }
    private var ink: Color { House.ink(colorScheme) }
    private var face: [Color] {
        guard colorScheme == .dark else { return Paper.sheet }
        return [isBright ? Self.graphite.bright : Self.graphite.still]
    }

    var body: some View {
        HStack(spacing: 7) {
            Text(verbatim: name).font(.system(size: 13, weight: isChosen ? .semibold : .medium)).foregroundStyle(ink.opacity(isBright ? 1 : 0.78))
            Text(count, format: .number).font(.system(size: 11)).monospacedDigit().foregroundStyle(ink.opacity(0.48))
            if waiting > 0 { CartMark(count: waiting) }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 11)
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(isHovered || isChosen ? 0.2 : 0.1), radius: isHovered || isChosen ? 3 : 1, y: 1)
        }
        // The shelf on show has a coloured edge.
        .overlay(alignment: .bottom) { if isChosen { House.accent.frame(height: 2) } }
        .overlay { if isTargeted { RoundedRectangle(cornerRadius: 3).strokeBorder(Paper.thread, lineWidth: 2) } }
        .scaleEffect(isTargeted ? 1.06 : 1)
        .animation(.snappy(duration: 0.18), value: isBright)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(count.formatted())"))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
