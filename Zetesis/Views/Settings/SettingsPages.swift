import SwiftUI

struct LibrarySettings: View {
    @Environment(LibraryModel.self) private var model
    @State private var added: [URL] = []
    @State private var refusal: String?

    var body: some View {
        @Bindable var window = model.window
        @Bindable var shoots = model.shoots
        GuideTitle(title: "Your library", text: "The folders Zetesis reads. It never moves your books, and writes nothing in them but your notes.")
        if let library = model.library {
            HStack(spacing: 10) {
                SettingsFigure(value: model.bookCount.formatted(), name: "Books")
                SettingsFigure(value: model.namedTopics.count.formatted(), name: "Topics")
                SettingsFigure(value: Self.size(of: model.engine?.databaseURL), name: "Index")
            }
            .padding(.bottom, 8)
            folder(library) { Button("Change…") { FolderPicker.chooseLibrary(for: model) } }
            ForEach(added, id: \.self) { url in
                folder(url) {
                    Button("Remove") { change { model.removeFolder(url) } }
                        .help("Takes its books out of the library. The files stay where they are.")
                }
            }
            Button("Add Folder…", systemImage: "plus") {
                change { refusal = FolderPicker.chooseFolders().compactMap(model.addFolder).first }
            }
            .controlSize(.large)
            .onChange(of: library, initial: true) { change {} }
            if let refusal { Label(refusal, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            SettingsSwitch(icon: "globe", title: "Shop window on the internet", text: WindowDesk.promise, isOn: $window.isOnline)
            if window.isOnline {
                SettingsSwitch(icon: "books.vertical", title: WindowDesk.ownBooksTitle, text: WindowDesk.ownBooksPromise,
                               isOn: Binding { window.asksAboutOwnBooks == true } set: { window.asksAboutOwnBooks = $0 })
            }
            SettingsSwitch(icon: "doc.richtext", title: "New papers from the internet", text: ShootDesk.promise, isOn: $shoots.isOnline)
        } else {
            SettingsAction(icon: "folder", title: "No library yet", text: "The guide helps you make one.", button: "Get Started") {
                model.settingsPage = nil
                model.guide.begin(library: nil)
            }
        }
    }

    private func folder(_ url: URL, @ViewBuilder trailing: () -> some View) -> some View {
        GuideRow(icon: "folder.fill", title: Text(verbatim: url.lastPathComponent),
                 text: Text(verbatim: url.deletingLastPathComponent().path(percentEncoded: false)), trailing: trailing)
    }

    /// Does something to the added folders, and shows them as they are after it.
    private func change(_ action: () -> Void) {
        action()
        added = model.library.map(LibraryFolders.urls) ?? []
    }

    private static func size(of url: URL?) -> String {
        let bytes = (try? url?.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

private struct SettingsFigure: View {
    let value: String
    let name: LocalizedStringKey

    var body: some View {
        GuideCard {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: value).font(.system(size: 26, weight: .semibold, design: .serif)).monospacedDigit()
                Text(name).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct UpdateSettings: View {
    @Environment(LibraryModel.self) private var model
    @State private var inBackground = BackgroundAgent.isInstalled
    @State private var topicFolders = false
    @State private var failure: String?

    var body: some View {
        GuideTitle(title: "Always up to date", text: "While Zetesis is open, every new book is indexed as soon as it has finished copying.")
        Group {
            SettingsAction(icon: "arrow.clockwise", title: "Look for new books",
                           text: model.lastUpdated.map { "Last updated \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Not updated yet",
                           button: "Update Now") { model.updater.run(now: true) }
                .disabled(model.updater.isRunning)
            SettingsSwitch(icon: "moon.fill", title: "Also update while Zetesis is closed",
                           text: "macOS starts the update by itself when a book is added.", isOn: $inBackground)
                .onChange(of: inBackground) { _, on in setBackground(on) }
            if let failure { Text(failure).foregroundStyle(.red) }
            SettingsSwitch(icon: "folder.badge.gearshape", title: "Keep topic folders in the library",
                           text: "A folder of links, one subfolder per topic. Nothing is moved; switching it off leaves the folder as it is.",
                           isOn: $topicFolders)
                .onChange(of: topicFolders) { _, on in model.setTopicFolders(on) }
            SettingsAction(icon: "hammer.fill", title: "Rebuild the Index from Scratch",
                           text: "For when something looks wrong. Your topics are kept.", button: "Rebuild") {
                model.updater.run(now: true, full: true)
            }
            .disabled(model.updater.isRunning)
        }
        .disabled(model.library == nil)
        .onAppear { topicFolders = model.library.map(LibraryLocation.keepsTopicFolders) ?? false }
    }

    private func setBackground(_ on: Bool) {
        guard on != BackgroundAgent.isInstalled else { return }
        Task {
            do {
                try await model.setBackgroundUpdates(on)
                failure = nil
            } catch {
                failure = error.localizedDescription
                inBackground = BackgroundAgent.isInstalled
            }
        }
    }
}

struct MeaningSettings: View {
    @Environment(LibraryModel.self) private var model
    @State private var isPrepared = EmbeddingTools.isPrepared
    @State private var tools = EmbeddingTools.find()

    var body: some View {
        GuideTitle(title: "Search by Meaning", text: "Describe what you look for, and find pages that say it in other words or in another language.")
        SettingsSwitch(icon: "sparkle.magnifyingglass", title: "Prepare search by meaning",
                       text: "Every page is read once, in the background, newest books first. For a large library this takes hours; each book is ready as soon as it is done.",
                       isOn: $isPrepared)
            .onChange(of: isPrepared) { _, on in model.setPreparesMeaning(on) }
            .disabled(model.library == nil || (tools == nil && !isPrepared))
        if tools == nil {
            GuideCard(isMarked: true) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("It needs llama.cpp and the bge-m3 model (605 MB). In Terminal:").font(.headline)
                    Text(verbatim: EmbeddingTools.installCommand + "\n" + EmbeddingTools.downloadCommand)
                        .font(.callout.monospaced()).textSelection(.enabled)
                    Button("Look Again") {
                        tools = EmbeddingTools.find()
                        model.refreshMeaningTools()
                    }
                }
            }
        }
        GuideRow(icon: "lightbulb", title: Text("Suggestions and similar books"),
                 text: Text("They use the same model and are ready in minutes, whether this is on or off.")) {}
    }
}

struct LanguageSettings: View {
    @State private var chosen = AppLanguage.chosen
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        GuideTitle(title: "Language", text: "The language of the buttons and menus. Your books are searched in every language.")
        LazyVGrid(columns: Self.columns, spacing: 10) {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    AppLanguage.chosen = language
                    chosen = language
                } label: {
                    GuideCard(isMarked: language == chosen) {
                        HStack {
                            Text(verbatim: language.name).font(.headline)
                            Spacer()
                            if language == chosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(House.accent) }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(language == chosen ? .isSelected : [])
            }
        }
        if chosen != AppLanguage.shown {
            SettingsAction(icon: "arrow.clockwise", title: "Open Zetesis again to see it", text: "The new language appears at the next launch.",
                           button: "Reopen Now", action: AppLanguage.reopen)
        }
    }
}

struct HelpSettings: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        GuideTitle(title: "Help", text: "How Zetesis works, and what to look at when it does not.")
        SettingsAction(icon: "map.fill", title: "Zetesis Guide", text: "The first steps, the topics and everything you can do.",
                       button: "Open Guide") {
            model.settingsPage = nil
            model.guide.begin(library: model.library)
        }
        SettingsAction(icon: "lock.fill", title: "Private Collection", text: "Books that show only after a password, away from children’s eyes.",
                       button: "Show Me How") {
            model.settingsPage = nil
            model.guide.begin(library: model.library, at: .privacy)
        }
        if model.privacy.hasPassword {
            SettingsAction(icon: "key.fill", title: "Password of the private collection", text: "To change it you need the one you have now.",
                           button: "Change…") { model.privacy.request = .change }
        }
        if !EngineInstall.hasTool("tesseract") {
            GuideRow(icon: "text.viewfinder", title: Text("Scanned books in Greek"),
                     text: Text("To read scanned Greek books, install it in Terminal:") + Text(verbatim: "\nbrew install tesseract tesseract-lang")) {}
        }
        SettingsAction(icon: "doc.text", title: "Log", text: "What the updates did, for when something went wrong.", button: "Open Log") {
            NSWorkspace.shared.open(LibraryLocation.log)
        }
        .disabled(!FileManager.default.fileExists(atPath: LibraryLocation.log.path))
    }
}
