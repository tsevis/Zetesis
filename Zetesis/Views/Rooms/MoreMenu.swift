import SwiftUI

/// What is not needed at every moment, in one place.
struct MoreMenu: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Menu {
            if model.canSearchByMeaning { Toggle("Search by Meaning", isOn: $model.searchesByMeaning) }
            SortPicker().pickerStyle(.menu)
            Divider()
            Button("AnaZetesis", systemImage: "text.book.closed") { AnaZetesis.open(nil) }
            Button("Update Index", systemImage: "arrow.clockwise") { model.updater.run(now: true) }
                .disabled(model.updater.isRunning)
            Divider()
            PrivateButtons()
            Divider()
            Button("Settings…", systemImage: "gearshape") { model.settingsPage = .library }
        } label: {
            // The open lock is a reminder that anyone can see the private books now.
            Label("More", systemImage: model.privacy.isOpen ? "lock.open" : "ellipsis")
        }
        .menuIndicator(.hidden)
        .help("Order, updates and settings")
    }
}

struct SortPicker: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var model = model
        if model.isQuerying {
            picker($model.sortOrder, LibraryModel.SortOrder.allCases)
        } else {
            // Without a search there is no relevance: the books stand by title, or the recent ones by date.
            let plain: LibraryModel.SortOrder = model.place(in: .shelves) == .recent ? .added : .title
            picker(Binding { [.hits, .added].contains(model.sortOrder) ? model.sortOrder : plain }
                   set: { model.sortOrder = $0 == plain ? .relevance : $0 },
                   model.place(in: .shelves) == .recent ? [.added, .hits] : [.title, .added, .hits])
        }
    }

    private func picker(_ order: Binding<LibraryModel.SortOrder>, _ choices: [LibraryModel.SortOrder]) -> some View {
        Picker("Sort", selection: order) {
            ForEach(choices) { choice in
                // By matches while searching, by the book's own pages otherwise.
                Text(choice == .hits && !model.isQuerying ? String(localized: "Pages") : choice.label).tag(choice)
            }
        }
        .help("Order of the books")
    }
}

/// Over what a search found: how it is shown and in what order, and where it can go from here.
struct SearchStrip: View {
    @Environment(LibraryModel.self) private var model
    let exportFailed: (String) -> Void

    var body: some View {
        @Bindable var model = model
        RoomStrip(places: [RoomPlace("Passages", false), RoomPlace("On the Shelves", true)], place: $model.showsShelves) {
            if model.canSearchByMeaning {
                Toggle("Search by Meaning", isOn: $model.searchesByMeaning).toggleStyle(.switch).controlSize(.mini)
                    .help("Also find pages about what you describe, even in other words or another language")
            }
            SortPicker().pickerStyle(.menu).labelsHidden().fixedSize()
            ExportMenu(failed: exportFailed).menuStyle(.button).labelStyle(.iconOnly).fixedSize()
            AskButton().fixedSize()
        }
        .background(RoomTrim())
    }
}
