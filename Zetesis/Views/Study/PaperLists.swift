import SwiftUI

/// Short items that may be papers: the person says what each is.
struct DoubtfulPapers: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let books = model.papers.doubtful.compactMap { model.booksByID[$0] }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Paper or Book?").font(.headline)
                Spacer()
                Button("All Are Books") { model.call(books, paper: false) }.controlSize(.small)
            }
            .padding(12)
            Divider()
            List(books) { book in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.title).font(.callout.weight(.medium)).lineLimit(2)
                        Text("\(book.pages) pages").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Paper") { model.call([book], paper: true) }
                    Button("Book") { model.call([book], paper: false) }
                }
                .controlSize(.small)
            }
            .listStyle(.plain)
            .overlay { if books.isEmpty { Text("Nothing is left to decide.").foregroundStyle(.secondary) } }
        }
        .frame(width: 440, height: 460)
    }
}

/// The works several of the papers cite and the library does not have, a card for each.
struct MissingPapers: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        let find = model.study.find
        let works = model.missingWorks.filter { PaperWall.has(find, in: [$0.work.title, $0.work.author, $0.work.year]) }
        CardShelves(items: works.map { Lacking(work: $0.work, citing: $0.citing) }, words: Text(works.isEmpty
            ? "None of the works you lack has these words."
            : "Works that three or more of your papers cite, and you do not have. Click one to look for it.")) { lacking in
            let work = lacking.work
            Menu { actions(work.title, work.author, lacking.citing) } label: {
                IndexCard(title: work.title, byline: [work.author, work.year].filter { !$0.isEmpty }.joined(separator: " · "),
                          mark: "\(lacking.citing.count)")
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .help("How many of your papers cite it")
        }
    }

    private struct Lacking: Identifiable {
        let work: PaperCatalog.MissingWork, citing: [Int64]
        var id: String { work.id }
    }

    @ViewBuilder
    private func actions(_ title: String, _ author: String, _ citing: [Int64]) -> some View {
        if let address = ScholarSearch.address(title: title, author: author) {
            Button("Look for It on Google Scholar") { openURL(address) }
        }
        Button("Copy the Title") { PaperPasteboard.copy(title) }
        Section("Cited By") {
            ForEach(citing.compactMap { model.booksByID[$0] }) { book in
                Button(model.paperTitle(book)) {
                    model.showPaper(book)
                }
            }
        }
    }
}

enum ScholarSearch {
    static func address(title: String, author: String) -> URL? {
        var address = URLComponents(string: "https://scholar.google.com/scholar")
        let surname = author.split(whereSeparator: { ",; ".contains($0) }).max { $0.count < $1.count } ?? ""
        address?.queryItems = [URLQueryItem(name: "q", value: "\"\(title)\" \(surname)".trimmingCharacters(in: .whitespaces))]
        return address?.url
    }
}

/// On a topic's shelf: its papers are in the room of the papers.
struct PapersElsewhere: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if case .topic(let topic) = model.place(in: .shelves), case let count = model.papersApart(in: topic), count > 0 {
            HStack {
                Label("This topic has papers too: \(count)", systemImage: "doc.richtext")
                Spacer()
                Button("See Them") {
                    model.showPapers(.topic(topic))
                    model.go(to: .study)
                }
                .buttonStyle(.link)
            }
            .font(.callout)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoomTrim())
            .overlay(alignment: .bottom) { Divider() }
        }
    }
}

/// For the menu of any book: what it is, when the engine took it for the other.
struct PaperOrBookButton: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]

    var body: some View {
        if !books.isEmpty {
            let areAllPapers = books.allSatisfy { model.papers.ids.contains($0.id) }
            Button(areAllPapers ? "This Is a Book" : "This Is a Paper") { model.call(books, paper: !areAllPapers) }
        }
    }
}
