import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @State private var exportError: String?

    var body: some View {
        @Bindable var model = model
        Group {
            if let page = model.settingsPage {
                SettingsView(page: page)
            } else if model.guide.isShown {
                GuideView()
            } else if model.library == nil {
                Onboarding()
            } else {
                Group {
                    if model.isShowingGalaxy { galaxy } else if model.isShowingRack { rack }
                    else if model.isShowingShelves { shelves } else { list }
                }
                .searchable(text: $model.searchText, placement: .toolbar,
                            prompt: model.isSearchingByMeaning ? "Describe what you are looking for"
                                                               : "Search the whole library")
                .toolbar { toolbar }
            }
        }
        .onChange(of: undoManager, initial: true) { _, manager in model.undoManager = manager }
        .onChange(of: model.reading, initial: true) { _, target in
            guard let target else { return }
            model.reading = nil
            openWindow(id: ReaderTarget.windowID, value: target)
        }
        .alert("The Export Failed", isPresented: .constant(exportError != nil)) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    private var list: some View {
        NavigationSplitView {
            sidebar
        } content: {
            ResultsView()
                .navigationSplitViewColumnWidth(min: 340, ideal: 460)
        } detail: {
            detail
        }
    }

    /// The shelves take the whole window; a chosen book opens beside them.
    private var shelves: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            ShelfView()
                .navigationTitle(model.shelfTitle)
                .navigationSubtitle(model.resultsSubtitle)
                .inspector(isPresented: isBookOpen) {
                    detail.inspectorColumnWidth(min: 320, ideal: 440, max: 620)
                }
        }
    }

    /// The duplicates stand on a rack of their own, whichever way the books are shown elsewhere.
    private var rack: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            DuplicateRack()
                .navigationTitle(model.shelfTitle)
                .navigationSubtitle(model.resultsSubtitle)
        }
    }

    /// Every book a star; the one chosen opens beside the sky.
    private var galaxy: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            GalaxyView()
                .navigationTitle(model.shelfTitle)
                .navigationSubtitle(model.resultsSubtitle)
                .inspector(isPresented: isBookOpen) {
                    detail.inspectorColumnWidth(min: 320, ideal: 440, max: 620)
                }
        }
    }

    private var sidebar: some View {
        SidebarView().navigationSplitViewColumnWidth(min: 190, ideal: 230, max: 320)
    }

    @ViewBuilder
    private var detail: some View {
        if model.isShowingReport {
            ReportDetailView()
        } else if let book = model.selectedBook {
            BookDetailView(book: book)
        } else if model.selectedBookIDs.count > 1 {
            SelectionView()
        } else {
            ContentUnavailableView("Choose a Book", systemImage: "book.closed",
                                   description: Text("Pages with matches appear here."))
        }
    }

    private var isBookOpen: Binding<Bool> {
        Binding { !model.selectedBookIDs.isEmpty } set: { if !$0 { model.selectedBookIDs = [] } }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        @Bindable var model = model
        ToolbarItemGroup(placement: .primaryAction) {
            Picker("View", selection: $model.showsShelves) {
                Label("List", systemImage: "list.bullet").tag(false)
                Label("Shelves", systemImage: "books.vertical").tag(true)
            }
            .pickerStyle(.segmented)
            .help("Show the books as a list or on shelves")

            if model.canSearchByMeaning {
                Toggle(isOn: $model.searchesByMeaning) {
                    Label("Search by Meaning", systemImage: "sparkle.magnifyingglass")
                }
                .help("Also find pages about what you describe, even in other words or another language")
            }

            Picker("Sort", selection: $model.sortOrder) {
                ForEach(LibraryModel.SortOrder.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            .help("Order of the books")

            ExportMenu { exportError = $0 }

            AskButton()

            Button {
                model.updater.run(now: true)
            } label: {
                Label("Update", systemImage: "arrow.clockwise")
            }
            .help("Check for new books now")
            .disabled(model.updater.isRunning)
        }
    }
}

/// No library yet, and the guide was put off.
struct Onboarding: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("Zetesis", systemImage: "books.vertical")
        } description: {
            Text("Your library has no books yet.")
        } actions: {
            Button("Get Started") { model.guide.begin(library: nil) }.buttonStyle(.borderedProminent)
            Button("Choose Folder…") { FolderPicker.chooseLibrary(for: model) }
        }
    }
}

@MainActor
enum FolderPicker {
    static func chooseLibrary(for model: LibraryModel) {
        if let url = choose(several: false).first { model.open(url) }
    }

    /// Folders to add to a library.
    static func chooseFolders() -> [URL] { choose(several: true) }

    private static func choose(several: Bool) -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = several
        panel.prompt = String(localized: "Choose")
        panel.message = several ? String(localized: "Folders with books") : String(localized: "The library folder")
        return panel.runModal() == .OK ? panel.urls : []
    }
}
