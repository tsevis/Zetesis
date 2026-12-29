import SwiftUI

/// The papers one under the other, by their titles, and beside them the places they are in.
struct PaperTable: View {
    @Environment(LibraryModel.self) private var model
    @State private var size = CGSize.zero

    /// A room narrower than this has the places in a menu.
    private static let narrow = 680.0, places = 224.0, widest = 980.0, gap = 14.0

    var body: some View {
        let isNarrow = size.width < Self.narrow
        HStack(alignment: .top, spacing: Self.gap) {
            if !isNarrow { PaperPlaces().frame(width: Self.places).hanging() }
            VStack(spacing: 0) {
                TableHead(isNarrow: isNarrow)
                Divider()
                PaperRows()
            }
            .frame(maxWidth: Self.widest)
            .hanging()
        }
        .padding(.horizontal, Self.gap)
        .padding(.bottom, Greenhouse.foot(in: size))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }
}

private struct TableHead: View {
    @Environment(LibraryModel.self) private var model
    let isNarrow: Bool

    var body: some View {
        @Bindable var study = model.study
        HStack(spacing: 10) {
            if isNarrow { PaperPlacesMenu() } else { PaperPlaceTitle() }
            if case .buildingOn = study.place { Button("Show All Papers") { model.showPapers(.all) }.buttonStyle(.houseLink) }
            Spacer(minLength: 8)
            Picker("Order", selection: $study.order) { ForEach(PaperList.Order.allCases) { Text($0.title).tag($0) } }
                .labelsHidden().fixedSize()
                .help("The essential: first the papers most of your others build on")
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
    }
}

private struct PaperRows: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    private static let tries = 3, pause = Duration.milliseconds(60)

    var body: some View {
        @Bindable var model = model
        let shown = model.listedPapers
        let doubtful = model.study.place == .unlabelled && model.study.find.isEmpty ? model.papers.doubtful.compactMap { model.booksByID[$0] } : []
        ScrollViewReader { scroller in
            List(selection: $model.selectedBookIDs) {
                ForEach(shown) { PaperTableRow(book: $0).tag($0.id).draggable(BookDrag.payload($0.id)) }
                if !doubtful.isEmpty {
                    Section {
                        ForEach(doubtful) { DoubtfulRow(book: $0).tag($0.id) }
                    } header: {
                        HStack {
                            Text("Paper or Book?")
                            Spacer()
                            Button("All Are Books") { model.call(doubtful, paper: false) }.controlSize(.small)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: Int64.self) { menu($0) } primaryAction: { ids in
                if let book = only(ids) { read(book) }
            }
            .task(id: model.study.sought) {
                guard let paper = model.study.sought else { return }
                // The list guesses how tall the rows are that it has not shown: the first time it only comes near.
                for _ in 0..<Self.tries where !Task.isCancelled {
                    scroller.scrollTo(paper, anchor: .center)
                    try? await Task.sleep(for: Self.pause)
                }
                if !Task.isCancelled { model.study.sought = nil }
            }
        }
        .overlay {
            if shown.isEmpty && doubtful.isEmpty {
                Text(model.study.find.isEmpty ? "Nothing here yet." : "No paper has these words in its title, author or year.")
                    .foregroundStyle(.secondary).padding()
            }
        }
    }

    private func only(_ ids: Set<Int64>) -> Book? { ids.count == 1 ? ids.first.flatMap { model.booksByID[$0] } : nil }

    @ViewBuilder
    private func menu(_ ids: Set<Int64>) -> some View {
        if let book = only(ids) {
            PaperMenu(book: book) { read(book) }
        } else {
            let books = ids.compactMap { model.booksByID[$0] }
            MoveToTopicMenu(books: books)
            PaperOrBookButton(books: books)
        }
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// A paper in the list: its label, how many of the others grew from it, and how far one is with it.
private struct PaperTableRow: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        let shoots = model.papers.weight(book.id), tray = model.tray(of: book)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.paperTitle(book)).font(.system(size: 15, weight: .medium, design: .serif)).lineLimit(2)
                let names = model.paperNames(book)
                if !names.isEmpty { Text(names).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if let tray { Label(tray.title, systemImage: tray.symbol).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).fixedSize() }
            if shoots > 0 {
                Label { Text(shoots, format: .number).monospacedDigit() } icon: { Image(systemName: "leaf") }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Plant.stem)
                    .frame(minWidth: 40, alignment: .trailing)
                    .help("Your papers that build on it: \(shoots)")
            }
        }
        .padding(.vertical, 6)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }
}

/// A short item that may be a paper: the person says what it is.
private struct DoubtfulRow: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(.system(size: 15, weight: .medium, design: .serif)).lineLimit(2)
                Text("\(book.pages) pages").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Paper") { model.call([book], paper: true) }
            Button("Book") { model.call([book], paper: false) }
        }
        .controlSize(.small)
        .padding(.vertical, 5)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}
