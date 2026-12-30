import AppKit
import SwiftUI

/// The main window: Settings, the guide, or the library's rooms.
struct ContentView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var exportError: String?

    var body: some View {
        Group {
            if let page = model.settingsPage {
                SettingsView(page: page).transition(.opacity.combined(with: .offset(y: reducesMotion ? 0 : 24)))
            } else if model.guide.isShown {
                GuideView()
            } else if model.library == nil {
                Onboarding()
            } else {
                RoomsView { exportError = $0 }.id(model.privacy.lockings)
            }
        }
        .animation(.smooth(duration: 0.28), value: model.settingsPage == nil)
        .tint(House.accent)
        .background(WindowTint())
        .onChange(of: undoManager, initial: true) { _, manager in model.undoManager = manager }
        .onChange(of: model.reading, initial: true) { _, target in
            guard let target else { return }
            model.reading = nil
            openWindow(id: ReaderTarget.windowID, value: target)
        }
        .sheet(item: Bindable(model.privacy).request) { PrivateSheet(request: $0) }
        .alert("The Export Failed", isPresented: .constant(exportError != nil)) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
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
