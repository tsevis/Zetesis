import SwiftUI

/// Where a work the library lacks can be looked for.
enum ScholarSearch {
    static func address(title: String, author: String) -> URL? {
        var address = URLComponents(string: "https://scholar.google.com/scholar")
        let surname = author.split(whereSeparator: { ",; ".contains($0) }).max { $0.count < $1.count } ?? ""
        address?.queryItems = [URLQueryItem(name: "q", value: "\"\(title)\" \(surname)".trimmingCharacters(in: .whitespaces))]
        return address?.url
    }
}

/// On a topic's shelf: its papers are in the room of the papers, or stand here as well.
struct PapersElsewhere: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if case .topic(let topic) = model.place(in: .shelves), case let apart = model.papersApart(in: topic),
           case let here = model.papersWelcome(in: topic), apart + here > 0 {
            HStack(spacing: 12) {
                if apart > 0 {
                    Label("This topic has papers too: \(apart)", systemImage: "doc.richtext")
                    Spacer()
                    Button("Put Them on This Shelf") { model.welcomePapers(on: topic) }.buttonStyle(.houseLink)
                } else {
                    Label("Papers on this shelf: \(here)", systemImage: "doc.richtext").foregroundStyle(.secondary)
                    Spacer()
                    Button("Keep Them off This Shelf") { model.welcomePapers(false, on: topic) }.buttonStyle(.houseLink)
                }
                Button("See Them") {
                    model.showPapers(.topic(topic))
                    model.go(to: .study)
                }
                .buttonStyle(.houseLink)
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
