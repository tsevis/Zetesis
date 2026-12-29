import SwiftUI

/// The books most like this one, whatever topic they are under. Nothing when books are not compared.
struct SimilarBooks: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    @State private var similar: [Int64] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !similar.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("Similar Books").font(.title3.bold())
                    Spacer(minLength: 8)
                    if model.room != .galaxy || model.table.showsGalaxy {
                        Button("Its Company", systemImage: Room.galaxy.symbol) { model.putOnTheTable(book) }
                            .buttonStyle(.houseLink).help("Put it on the round table, with the books that have to do with it")
                    }
                }
                ForEach(similar.compactMap { model.booksByID[$0] }) { other in
                    Button { model.selectedBookIDs = [other.id] } label: {
                        BookRow(book: other).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        }
        .task(id: "\(book.id)|\(model.desk.hasVectors)") {
            let found = await model.desk.similar(to: book.id)
            if !Task.isCancelled { similar = found }
        }
    }
}
