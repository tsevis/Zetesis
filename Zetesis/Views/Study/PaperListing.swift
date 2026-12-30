import SwiftUI

/// A list with papers in it: they are chosen, opened, dragged and asked about in the same way wherever they stand.
struct PaperListing<Content: View>: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @ViewBuilder let content: Content

    private static var tries: Int { 3 }
    private static var pause: Duration { .milliseconds(60) }

    var body: some View {
        @Bindable var model = model
        ScrollViewReader { scroller in
            List(selection: $model.selectedBookIDs) { content }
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
    }

    private func only(_ ids: Set<Int64>) -> Book? { ids.count == 1 ? ids.first.flatMap { model.booksByID[$0] } : nil }

    @ViewBuilder
    private func menu(_ ids: Set<Int64>) -> some View {
        if let book = only(ids) {
            PaperMenu(book: book) { read(book) }
        } else if !ids.isEmpty {
            let books = ids.compactMap { model.booksByID[$0] }
            MoveToTopicMenu(books: books)
            PaperOrBookButton(books: books)
        }
    }

    private func read(_ book: Book) {
        openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil))
    }
}

/// A paper in a list: its label, why it stands there, and how far one is with it.
struct PaperRow: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    /// Its number among the lessons of a course.
    var number: Int?

    private static let numbers = 26.0

    var body: some View {
        let tray = model.tray(of: book)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let number {
                Group {
                    if tray == .done { Image(systemName: "checkmark").foregroundStyle(House.accent) } else { Text(number, format: .number) }
                }
                .font(.system(size: 14, weight: .medium, design: .serif)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: Self.numbers, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.paperTitle(book)).font(.system(size: 15, weight: .medium, design: .serif)).lineLimit(2)
                let names = model.paperNames(book)
                if !names.isEmpty { Text(names).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                PaperReason(book: book)
            }
            Spacer(minLength: 8)
            if let tray { Label(tray.title, systemImage: tray.symbol).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).fixedSize() }
        }
        .padding(.vertical, 6)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
        .tag(book.id)
        .draggable(BookDrag.payload(book.id))
    }
}

/// Why a paper is worth reading, as far as the library knows: how many papers cite it or, when none does, how many it cites.
struct PaperReason: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        let citing = model.papers.weight(book.id), cited = citing > 0 ? 0 : model.papers.before(book.id).count
        if citing > 0 {
            reason("Your papers that cite it: \(citing)")
        } else if cited > 0 {
            reason("Of your papers, it cites: \(cited)")
        }
    }

    private func reason(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
    }
}
