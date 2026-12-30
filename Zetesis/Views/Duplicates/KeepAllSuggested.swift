import SwiftUI

/// Takes every suggestion of the rack at once. It reads the files that were not in view yet, and says what will go
/// before anything does.
struct KeepAllSuggested: View {
    @Environment(LibraryModel.self) private var model
    @State private var isReading = false
    @State private var suggested: SuggestedCopies?

    var body: some View {
        let read = model.copiesRead
        HStack(spacing: 8) {
            if isReading {
                ProgressView(value: Double(read.done), total: Double(max(read.all, 1))).frame(width: 90)
                Text("Reading the files…").foregroundStyle(.secondary)
                Button("Stop") { isReading = false }
            } else {
                Button("Keep All Suggested…") { start() }
                    .help("Of the copies of one edition keeps the one with the green ribbon; the others go to the folder “_Duplicates”")
                    .disabled(!model.libraryIsReachable)
            }
        }
        .onChange(of: isReading && read.done == read.all) { _, isDone in
            if isDone { (isReading, suggested) = (false, model.suggestedCopies) }
        }
        // The rack is not what it was: what was counted on it no longer holds.
        .onChange(of: model.twins.groups) {
            suggested = nil
            if isReading { model.readAllCopies() }
        }
        .alert("Keep every suggested copy?", isPresented: Binding { suggested != nil } set: { if !$0 { suggested = nil } }, presenting: suggested) { all in
            if all.others.isEmpty {
                Button("OK") {}
            } else {
                Button("Keep Them") { model.keep(all) }
                Button("Cancel", role: .cancel) {}
            }
        } message: { all in
            Text(verbatim: message(all))
        }
    }

    private func start() {
        model.readAllCopies()
        isReading = true
    }

    private func message(_ all: SuggestedCopies) -> String {
        guard !all.others.isEmpty else {
            return String(localized: "There is nothing to take at once: what is on the rack is for you to decide.")
        }
        return [String(localized: "Copies that stay: \(all.kept.count). Copies that go to the folder “_Duplicates”: \(all.others.count)."),
                String(localized: "Only copies of the same edition are taken."),
                all.left > 0 ? String(localized: "Left for you to decide: \(all.left).") : nil,
                String(localized: "Nothing is deleted. ⌘Z or “Bring Them Back” returns them.")]
            .compactMap { $0 }.joined(separator: "\n\n")
    }
}
