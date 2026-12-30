import SwiftUI

/// What can be done with a paper, for every place that shows one.
struct PaperMenu: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    let read: () -> Void

    var body: some View {
        OpenBookButtons(book: book, read: read)
        AuthorButtons(book: book)
        ReadingMenu(book: book)
        CourseMenu(book: book)
        Divider()
        CiteButtons(book: book)
        Divider()
        MoveToTopicMenu(books: [book])
        Button("This Is a Book") { model.call([book], paper: false) }
    }
}

/// Where a paper stands in its topic's course.
private struct CourseMenu: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        if let part = model.part(of: book) {
            Menu("Place in the Course") {
                Picker("Place in the Course", selection: Binding { part } set: { model.place(book, in: $0) }) {
                    ForEach(Course.Part.lessons) { Text($0.title).tag($0) }
                    Text("Not a Lesson").tag(Course.Part.further)
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Divider()
                Button("Earlier") { model.move(book, by: -1) }.disabled(!model.canMove(book, by: -1))
                Button("Later On") { model.move(book, by: 1) }.disabled(!model.canMove(book, by: 1))
                Divider()
                Button("As Zetesis Placed It") { model.place(book, in: nil) }
            }
        }
    }
}

/// How far one is with a paper.
struct ReadingMenu: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        let tray = model.tray(of: book)
        Menu {
            Picker("Reading Progress", selection: Binding { tray } set: { model.put(book, in: $0) }) {
                Text("Unread").tag(StudyRecord.Tray?.none)
                ForEach(StudyRecord.Tray.allCases) { Label($0.title, systemImage: $0.symbol).tag(StudyRecord.Tray?.some($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            if let tray { Label(tray.title, systemImage: tray.symbol) } else { Label("Unread", systemImage: "circle") }
        }
    }
}

extension StudyRecord.Tray {
    var title: LocalizedStringKey {
        switch self {
        case .toRead: "For Later"
        case .reading: "Reading"
        case .done: "Read Already"
        }
    }

    var symbol: String {
        switch self {
        case .toRead: "bookmark.fill"
        case .reading: "circle.lefthalf.filled"
        case .done: "checkmark.circle"
        }
    }
}

struct CiteButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: Book

    var body: some View {
        Button("Copy Citation") { PaperPasteboard.copy(model.paperCitation(book).text) }
        Button("Copy as BibTeX") { PaperPasteboard.copy(bibtex: [book], of: model) }
    }
}

@MainActor
enum PaperPasteboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func copy(bibtex books: [Book], of model: LibraryModel) {
        copy(PaperCitation.bibtex(books.map(model.paperCitation).sorted { ($0.author, $0.year) < ($1.author, $1.year) }))
    }
}
