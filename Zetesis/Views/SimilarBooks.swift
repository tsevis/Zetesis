import SwiftUI

/// The books most like this one, whatever topic they are under. Nothing when books are not compared.
struct SimilarBooks: View {
    @Environment(LibraryModel.self) private var model
    let book: Book
    @State private var similar: [Int64] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !similar.isEmpty {
                Text("Similar Books").font(.title3.bold())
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
