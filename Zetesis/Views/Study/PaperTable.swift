import SwiftUI

/// Papers one under the other, whatever their topic: all of them, those kept for later, or what was looked for.
struct PaperTable: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            head
            Divider()
            rows
        }
    }

    private var head: some View {
        @Bindable var study = model.study
        return HStack(spacing: 10) {
            Group {
                if study.find.isEmpty { PaperPlaceTitle(place: model.studyPlace) } else { Text("Found: \(model.listedPapers.count)") }
            }
            .font(.system(size: 19, weight: .medium, design: .serif)).lineLimit(1)
            Spacer(minLength: 8)
            Picker("Order", selection: $study.order) { ForEach(PaperList.Order.allCases) { Text($0.title).tag($0) } }
                .labelsHidden().fixedSize()
                .help("The essential: first the papers most of your others cite")
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
    }

    private var rows: some View {
        let shown = model.listedPapers
        let doubtful = model.studyPlace == .unlabelled && model.study.find.isEmpty ? model.papers.doubtful.compactMap { model.booksByID[$0] } : []
        return PaperListing {
            ForEach(shown) { PaperRow(book: $0) }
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
        .overlay {
            if shown.isEmpty && doubtful.isEmpty {
                Text(model.study.find.isEmpty ? "Nothing here yet." : "No paper has these words in its title, author or year.")
                    .foregroundStyle(.secondary).padding()
            }
        }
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
