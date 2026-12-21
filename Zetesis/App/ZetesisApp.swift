import SwiftUI

@main
enum Launch {
    static func main() {
        AppLanguage.applyDefault()
        ZetesisApp.main()
    }
}

struct ZetesisApp: App {
    @State private var model = LibraryModel()
    /// The splash screen, shown at every launch and again from About Zetesis.
    /// Not at the first one, which opens the guide.
    @State private var isAboutPresented = LibraryLocation.library != nil

    var body: some Scene {
        Window("Zetesis", id: "main") {
            AboutPresentation(isPresented: isAboutPresented, dismiss: { isAboutPresented = false }) {
                ContentView()
            }
            .environment(model)
            .frame(minWidth: 960, minHeight: 600)
        }
        .commands {
            // Replaces the standard About panel with the splash screen.
            CommandGroup(replacing: .appInfo) {
                Button("About Zetesis") { isAboutPresented = true }
            }
            SettingsCommands(model: model)
            CommandGroup(replacing: .help) {
                Button("Zetesis Guide") { model.guide.begin(library: model.library) }
            }
            CommandGroup(after: .newItem) {
                Button("Update Index") { model.updater.run(now: true) }
                    .keyboardShortcut("r")
                    .disabled(model.library == nil)
            }
        }

        WindowGroup("Reader", id: ReaderTarget.windowID, for: ReaderTarget.self) { $target in
            if let target {
                ReaderView(target: target)
                    .environment(model)
                    .frame(minWidth: 760, minHeight: 560)
            }
        }
        .defaultSize(width: 1100, height: 820)
    }
}

/// Settings open in the main window, which may be closed while a reader is open.
struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let model: LibraryModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                openWindow(id: "main")
                model.settingsPage = .library
            }
            .keyboardShortcut(",")
            .disabled(model.guide.isShown)
        }
    }
}

/// What a reader window shows: a book, the search whose hits it lists, and the page to open at.
struct ReaderTarget: Codable, Hashable {
    static let windowID = "reader"
    let bookID: Int64
    let query: String
    let terms: [String]
    let page: Int
    let rowid: Int64?
    /// The book's pages nearest in meaning to the search, best first; nil for a search by words
    /// (and for reader windows saved before search by meaning, which restore without it).
    let nearest: [Int64]?
}
