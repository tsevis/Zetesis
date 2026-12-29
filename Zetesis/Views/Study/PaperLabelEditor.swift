import SwiftUI

/// Puts a paper's label right: its title, its authors and its year, where its own pages were read badly.
struct PaperLabelEditor: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let book: Book
    @State private var label: StudyRecord.Correction

    init(book: Book, citation: PaperCitation) {
        self.book = book
        _label = State(initialValue: StudyRecord.Correction(title: citation.title, author: citation.author, year: citation.year))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Correct the Details").font(.headline)
            Form {
                TextField("Title", text: $label.title, axis: .vertical).lineLimit(1...4)
                TextField("Authors", text: $label.author, axis: .vertical).lineLimit(1...4)
                TextField("Year", text: $label.year).frame(width: 130)
            }
            Text("The file does not change. Part the authors with commas.").font(.caption).foregroundStyle(.secondary)
            HStack {
                if model.papers.entry(book.id)?.isCorrected == true {
                    Button("As Zetesis Read It") { finish(nil) }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { finish(label.tidy) }.keyboardShortcut(.defaultAction).disabled(!label.tidy.isFit)
            }
        }
        .padding(16)
        .frame(width: 400)
    }

    private func finish(_ label: StudyRecord.Correction?) {
        model.correct(book, label)
        dismiss()
    }
}
