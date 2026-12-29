import SwiftUI

/// The two ways to say no to a book of the window: it is not about the topic, or it is not wanted anywhere.
struct RefusalButtons: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook

    var body: some View {
        Button("Not About This Topic") { model.refuse(book) }
            .help("Zetesis learns: this book and those like it leave the window of this topic")
        Button("Not Interested") { model.hideFromWindow(book) }
    }
}

/// What a topic is about, as the person says it: the words to ask with, and the books that are not about it.
struct TopicLessonsView: View {
    @Environment(LibraryModel.self) private var model
    let topic: String
    @Binding var isShown: Bool
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Words to Ask With").font(.headline)
            TextField("Words", text: $draft).onSubmit(ask)
            Text("Part them with commas. If the topic’s name has other meanings too, write here what it is about.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Zetesis Picks") {
                    model.ask(about: topic, with: nil)
                    isShown = false
                }
                Spacer()
                Button("Ask", action: ask).keyboardShortcut(.defaultAction)
            }
            if let refused = model.window.lessons[topic]?.refused, !refused.isEmpty {
                Divider()
                Text("Not About This Topic").font(.headline)
                Text("Books like these stay out too.").font(.caption).foregroundStyle(.secondary)
                ScrollView { VStack(alignment: .leading, spacing: 6) { ForEach(refused.reversed(), content: row) } }.frame(maxHeight: 180)
            }
        }
        .padding(16)
        .frame(width: 340)
        .onAppear { draft = model.windowWords(for: topic).joined(separator: ", ") }
    }

    private func row(_ refusal: TopicLessons.Refusal) -> some View {
        HStack {
            Text(verbatim: refusal.book.mainTitle).lineLimit(1).help(Text(verbatim: "\(refusal.book.title)\n\(refusal.book.byline)"))
            Spacer()
            Button("Take Back", systemImage: "arrow.uturn.backward") { model.forget(refusal, in: topic) }
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .help("The book is about this topic after all")
        }
    }

    private func ask() {
        let words = draft.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // The words Zetesis picks stay its own to change.
        if words != model.windowWords(for: topic) { model.ask(about: topic, with: words.isEmpty ? nil : words) }
        isShown = false
    }
}

/// What came of a "no", with the way back.
struct LearnedNotice: View {
    @Environment(LibraryModel.self) private var model
    let learned: WindowDesk.Learned

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "graduationcap").foregroundStyle(.secondary).accessibilityHidden(true)
            Text("Not about this topic: \(learned.book.mainTitle)").lineLimit(1).frame(maxWidth: 380).fixedSize(horizontal: false, vertical: true)
            if learned.others > 0 { Text("Others like it that left: \(learned.others)").foregroundStyle(.secondary).monospacedDigit() }
            if let refusal = model.window.lessons[learned.topic]?.refused.first(where: { $0.id == learned.book.id }) {
                Button("Take Back") { model.forget(refusal, in: learned.topic) }.controlSize(.small)
            }
            Button("Close", systemImage: "xmark") { model.window.learned = nil }.labelStyle(.iconOnly).buttonStyle(.plain)
        }
    }
}
