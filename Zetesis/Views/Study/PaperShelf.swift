import SwiftUI

/// One ledge of the board with its papers, and the name of the part that begins there.
struct PaperShelf: View {
    let shelf: CourseShelves.Shelf
    let books: [Book]
    let layout: BoardLayout
    /// The paper to read now.
    let next: Int64?
    var hasTitle = true
    let choose: (Book) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if shelf.isFirst && hasTitle { PartTitle(shelf.part.title) }
            HStack(alignment: .top, spacing: 0) {
                ForEach(books) { book in
                    StandingPaper(book: book, page: layout.page, isNext: book.id == next) { choose(book) }.frame(width: layout.slot)
                }
                Spacer(minLength: 0)
            }
            .background(alignment: .top) { CourseLedge().padding(.top, layout.page - CourseLedge.standing) }
        }
    }
}

/// A paper that stands on a ledge: its first page, and under it what it is.
private struct StandingPaper: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let book: Book
    let page: Double
    let isNext: Bool
    let choose: () -> Void

    var body: some View {
        let isChosen = model.selectedBookIDs.contains(book.id), tray = model.tray(of: book)
        VStack(spacing: CourseLedge.height - CourseLedge.standing + 5) {
            FirstPage(book: book, height: page)
                .overlay { if isNext { RoundedRectangle(cornerRadius: 3).strokeBorder(House.accent, lineWidth: 2.5).padding(-4) } }
                .overlay(alignment: .topTrailing) { if let tray { TrayBadge(tray: tray).offset(x: 9, y: -9) } }
            VStack(spacing: 1) {
                Text(model.paperTitle(book)).font(.system(size: 12, weight: .medium, design: .serif)).lineLimit(2)
                let names = model.paperNames(book)
                if !names.isEmpty { Text(names).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background { if isChosen { RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.14)) } }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: choose)
        .simultaneousGesture(TapGesture(count: 2).onEnded(read))
        .contextMenu { PapersMenu(ids: isChosen ? model.selectedBookIDs : [book.id]) }
        .draggable(BookDrag.payload(book.id))
        .help(model.paperTitle(book))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityValue(tray.map { Text($0.title) } ?? Text(verbatim: ""))
        .accessibilityAction(.default, choose)
        .accessibilityAction(named: Text("Read"), read)
    }

    private func read() { openWindow(id: ReaderTarget.windowID, value: model.readerTarget(for: book, page: 1, rowid: nil)) }
}

/// How far one is with a paper, on its corner.
private struct TrayBadge: View {
    let tray: StudyRecord.Tray

    private static let read = Color(.sRGB, red: 0.22, green: 0.45, blue: 0.33)

    var body: some View {
        Image(systemName: tray == .done ? "checkmark" : tray.symbol)
            .font(.system(size: 10, weight: .bold)).foregroundStyle(House.chalk)
            .frame(width: 21, height: 21)
            .background(tray == .done ? Self.read : House.ink, in: Circle())
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}
