import CoreSpotlight
import SwiftUI

@main
enum Launch {
    static func main() {
        AppLanguage.applyDefault()
        ZetesisApp.main()
    }
}

struct ZetesisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = LibraryModel()
    /// The splash screen, shown at every launch and again from About Zetesis.
    /// Not at the first one, which opens the guide.
    @State private var isAboutPresented = LibraryLocation.library != nil
    /// The splash screen of the launch, which nobody has to put away.
    @State private var isOpening = true
    /// Long enough to be seen, and the longest it waits for books that do not come.
    private static let seen = Duration.milliseconds(900), patience = Duration.seconds(6), step = Duration.milliseconds(50)

    var body: some Scene {
        Window("Zetesis", id: "main") {
            AboutPresentation(isPresented: isAboutPresented, isOpening: isOpening, dismiss: closeAbout) {
                ContentView()
            }
            .environment(model)
            .frame(minWidth: 1010, minHeight: 600)
            .task { await finishOpening() }
            .onOpenURL { address in
                if model.open(address: address) { closeAbout() }
            }
            .onContinueUserActivity(CSSearchableItemActionType) { found in
                guard let key = found.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
                closeAbout()
                model.show(Sibling.Asked(key: key))
            }
        }
        .commands {
            // Replaces the standard About panel with the splash screen.
            CommandGroup(replacing: .appInfo) {
                Button("About Zetesis") { (isOpening, isAboutPresented) = (false, true) }
            }
            SettingsCommands(model: model, isAboutPresented: $isAboutPresented)
            RoomCommands(model: model)
            CommandGroup(replacing: .help) {
                Button("Zetesis Guide") {
                    isAboutPresented = false
                    model.settingsPage = nil
                    model.guide.begin(library: model.library)
                }
                Button("Hiding Books with a Password") {
                    isAboutPresented = false
                    model.settingsPage = nil
                    model.guide.begin(library: model.library, at: .privacy)
                }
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
        // Nothing of the window stands between the reader and the room.
        .windowStyle(.hiddenTitleBar)
        .defaultSize(ReaderTarget.roomSize)
        // An address from AnaZetesis belongs to the main window.
        .handlesExternalEvents(matching: [])
    }

    /// The splash screen gives way to the library as soon as its books are read.
    private func finishOpening() async {
        guard isOpening, isAboutPresented else { return }
        let start = ContinuousClock.now
        try? await Task.sleep(for: Self.seen)
        while isAboutPresented, model.engine == nil, .now - start < Self.patience { try? await Task.sleep(for: Self.step) }
        // By now it may have been put away, and asked for again from the menu.
        if isOpening { closeAbout() }
    }

    private func closeAbout() { isAboutPresented = false }
}

/// Settings open in the main window, which may be closed while a reader is open.
struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let model: LibraryModel
    /// The splash screen would hide them.
    @Binding var isAboutPresented: Bool

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                openWindow(id: "main")
                isAboutPresented = false
                model.settingsPage = .library
            }
            .keyboardShortcut(",")
        }
    }
}

/// What a reader window shows: a book, the search whose hits it lists, and the page to open at.
struct ReaderTarget: Codable, Hashable {
    static let windowID = "reader"
    /// The room takes nearly the whole screen.
    @MainActor static var roomSize: CGSize {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        return CGSize(width: screen.width * 0.94, height: screen.height * 0.96)
    }
    let bookID: Int64
    /// The book's key: another library has another book of the same number. Nil in windows saved before it was kept.
    let key: String?
    let query: String
    let terms: [String]
    let page: Int
    let rowid: Int64?
    /// The book's pages nearest in meaning to the search, best first; nil for a search by words
    /// (and for reader windows saved before search by meaning, which restore without it).
    let nearest: [Int64]?
}
