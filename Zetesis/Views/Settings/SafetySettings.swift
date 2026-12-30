import SwiftUI

/// The dated copies of the topics and the choices, each with a button to go back to it.
struct SafetySettings: View {
    @Environment(LibraryModel.self) private var model
    @State private var copies: [SafetyCopy] = []
    @State private var chosen: SafetyCopy?
    @State private var isBusy = false
    @State private var failure: String?

    private static let shown = 5

    var body: some View {
        GuideRow(icon: "clock.arrow.circlepath", title: Text("Safety copies"),
                 text: Text("Your topics and choices are copied by themselves whenever they change. Your notes are in the books.")) {
            if !copies.isEmpty {
                Menu("Go Back to…") {
                    ForEach(copies.prefix(Self.shown)) { copy in button(copy) }
                    if copies.count > Self.shown {
                        Menu("Older") { ForEach(copies.dropFirst(Self.shown)) { copy in button(copy) } }
                    }
                }
                .fixedSize()
                .disabled(isBusy)
            }
        }
        .task(id: model.library) { await look() }
        .alert("Go back to this copy?", isPresented: Binding { chosen != nil } set: { if !$0 { chosen = nil } }, presenting: chosen) { copy in
            Button("Go Back") { goBack(to: copy) }
            Button("Cancel", role: .cancel) {}
        } message: { copy in
            Text("Your topics and choices will be as they were on \(Self.name(copy)). What you have now is copied first, so you can come back to it.")
        }
        if let failure { Text(failure).foregroundStyle(.red) }
    }

    private func button(_ copy: SafetyCopy) -> some View {
        Button { chosen = copy } label: { Text("\(Self.name(copy)) · \(copy.topics) books") }
    }

    private static func name(_ copy: SafetyCopy) -> String { copy.date.formatted(date: .abbreviated, time: .shortened) }

    private func look() async {
        guard let library = model.library else { return copies = [] }
        do { copies = try await SafetyCopyStore.all(for: library) } catch { failure = error.localizedDescription }
    }

    private func goBack(to copy: SafetyCopy) {
        isBusy = true
        Task {
            do {
                try await model.goBack(to: copy)
                failure = nil
            } catch {
                failure = error.localizedDescription
            }
            await look()
            isBusy = false
        }
    }
}
