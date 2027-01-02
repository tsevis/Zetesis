import SwiftUI

/// Where books can be put by hand: under a topic, or under a language.
struct FilingMenus: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]

    var body: some View {
        if !books.isEmpty {
            if AskBooksButton.canAsk(books.count) {
                AskBooksButton(books: books)
                Divider()
            }
            Menu("Move to Topic") {
                ForEach(model.topics, id: \.name) { topic in
                    Button(Topic.displayName(topic.name)) { model.setTopic(topic.name, for: books) }
                }
            }
            Menu("Move to Language") { LanguageButtons(books: books) }
            if model.isPrivate(books) {
                Button("Take Out of the Private Collection", systemImage: "lock.open") { model.takeOutOfPrivate(books) }
            } else {
                Button("Move to the Private Collection", systemImage: "lock") { model.makePrivate(books) }
            }
        }
    }
}

/// The languages of the library, and under them all the others.
struct LanguageButtons: View {
    @Environment(LibraryModel.self) private var model
    let books: [Book]

    var body: some View {
        let own = model.languageCodes.filter { !$0.isEmpty }
        ForEach(own, id: \.self, content: button)
        Divider()
        Menu("Other Language") { ForEach(others(than: own), id: \.self, content: button) }
        if books.contains(where: { model.languages.chosen.codes[$0.key] != nil }) {
            Divider()
            Button("As It Was Recognised") { model.setLanguage(nil, for: books) }
        }
    }

    private func button(_ code: String) -> some View {
        Button(BookFact.language.name(of: code)) { model.setLanguage(code, for: books) }
    }

    private func others(than own: [String]) -> [String] {
        ChosenLanguages.offered.filter { !own.contains($0) }.map { ($0, BookFact.language.name(of: $0)) }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }.map(\.0)
    }
}
