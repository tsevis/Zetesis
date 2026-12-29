import SwiftUI

/// The wall itself: shelf under shelf of papers, and over the first one, on the rail of the shelf above it, what they are.
struct PaperRack: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var size = CGSize.zero
    @FocusState private var isFocused: Bool

    private static let margin = 30.0, gap = 20.0, narrowest = 176.0
    /// What shows of the shelf above the first: the strip of the room floats over its board, and its rail holds the words.
    private static let top = 146.0
    private static let head = "head"
    private static let rail = RackShelf.height - RackShelf.rail

    var body: some View {
        let shown = model.papersOnWall
        let columns = max(1, Int((size.width - 2 * Self.margin + Self.gap) / (Self.narrowest + Self.gap)))
        let shelves = stride(from: 0, to: shown.count, by: columns).map { Array(shown[$0..<min($0 + columns, shown.count)]) }
        ScrollViewReader { wall in
            ScrollView {
                LazyVStack(spacing: 0) {
                    WallWords(count: shown.count).frame(height: Self.rail).padding(.top, Self.top - Self.rail)
                        .background { RackBoards(from: Self.top - RackShelf.height) }
                        .id(Self.head)
                    ForEach(shelves.indices, id: \.self) { n in
                        shelf(shelves[n], columns: columns).background { RackBoards() }.id(n)
                    }
                    // Empty shelves down to the foot of the room.
                    RackBoards().frame(height: max(0, size.height - Self.top - Double(shelves.count) * RackShelf.height))
                }
            }
            .onChange(of: model.study.sought, initial: true) { _, paper in
                guard let paper else { return }
                if let at = shown.firstIndex(where: { $0.id == paper }) {
                    withAnimation(.smooth(duration: 0.4)) { Self.reach(at / columns, on: wall) }
                }
                model.study.sought = nil
            }
            // Beside an open paper the wall is narrower, and its shelves are filled again.
            .onChange(of: columns) { _, columns in
                guard let at = shown.firstIndex(where: { model.selectedBookIDs == [$0.id] }) else { return }
                Self.reach(at / columns, on: wall)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand { step($0, shown, columns) }
        .onKeyPress(.return) {
            guard let book = model.selectedBook else { return .ignored }
            read(book)
            return .handled
        }
        .onAppear { isFocused = true }
    }

    /// With the first shelf comes what is said over it.
    private static func reach(_ shelf: Int, on wall: ScrollViewProxy) {
        if shelf == 0 { wall.scrollTo(head, anchor: .top) } else { wall.scrollTo(shelf, anchor: .center) }
    }

    private func shelf(_ papers: [Book], columns: Int) -> some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(papers) { book in
                StandingPaper(book: book) { read(book) }.frame(maxWidth: .infinity)
            }
            // The last shelf keeps the places of the others.
            ForEach(papers.count..<max(columns, papers.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
        .padding(.horizontal, Self.margin)
        .frame(height: RackShelf.height, alignment: .top)
        .overlay(alignment: .top) { RackLip().offset(y: RackShelf.lip) }
    }

    private func step(_ way: MoveCommandDirection, _ shown: [Book], _ columns: Int) {
        guard !shown.isEmpty else { return }
        let by = switch way {
        case .left: -1
        case .right: 1
        case .up: -columns
        case .down: columns
        @unknown default: 0
        }
        let next = shown.firstIndex { model.selectedBookIDs == [$0.id] }.map { $0 + by } ?? 0
        guard shown.indices.contains(next) else { return }
        model.selectedBookIDs = [shown[next].id]
        model.study.sought = shown[next].id
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// What stands on the wall, in a sentence.
private struct WallWords: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            words
            if case .buildingOn = model.study.place {
                Button("Show All Papers") { model.showPapers(.all) }.buttonStyle(.link)
            }
        }
        .font(.system(size: 14, design: .serif))
        .foregroundStyle(RackShelf.ink(colorScheme).opacity(0.85))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private var words: Text {
        let study = model.study
        if count == 0 { return study.find.isEmpty ? Text("Nothing here yet.") : Text("No paper has these words in its title, author or year.") }
        if !study.find.isEmpty { return Text("Papers found: \(count)") }
        switch study.place {
        case .later: return Text("What you kept to read later.")
        case .buildingOn(let id): return Text("Your papers that build on “\(model.booksByID[id].map(model.paperTitle) ?? "")”.")
        case .all, .topic, .missing:
            return study.order == .newest ? Text("The newest first.")
                : Text("First the papers most of your others build on. The number says how many do.")
        }
    }
}
