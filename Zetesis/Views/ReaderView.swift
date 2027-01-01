import OSLog
import PDFKit
import SwiftUI

/// The reading room: a book open at a page, alone in the window, with a place out of focus round it.
/// A click on the margin brings up the room's choices; the pages a search found stand in a slip at the side.
struct ReaderView: View {
    private static let footRoom: CGFloat = 30
    /// The window's own buttons stand in the top left corner.
    private static let headRoom: CGFloat = 30
    /// How long a word to the reader stays.
    private static let notice: Duration = .seconds(4)
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.dismiss) private var dismiss
    let target: ReaderTarget
    @State private var hits: [PageHit] = []
    /// How many of `hits` contain the words; the rest are near the search in meaning.
    @State private var wordHits = 0
    /// The slip lists every page of a book that has no PDF, opened without a search.
    @State private var listsEveryPage = false
    @State private var current: PageHit.ID?
    @State private var page: Int
    /// The pages of the file on the table; the index's count until the file has been opened.
    @State private var count = 0
    @State private var showsHits: Bool
    /// The index did not answer: that nothing was found would not be true.
    @State private var isUnread = false
    @State private var menuAt: CGPoint?
    @State private var menuSize = CGSize(width: RoomMenu.width, height: 360)
    @State private var picture: CGImage?
    @State private var notes = NoteBook(drafts: LibraryLocation.noteDrafts)
    @State private var showsNotes = false
    @State private var voice = ReadingVoice()
    /// Every page of a book that has no PDF, once the voice has begun to read it.
    @State private var leaves: [PageHit] = []
    @AppStorage(RoomChoice.layout) private var layout = PageLayout.two
    @AppStorage(RoomChoice.scene) private var scene = RoomScene.library
    @AppStorage(RoomChoice.margin) private var margin = RoomChoice.usualMargin
    @AppStorage(RoomPicture.key) private var picturePath = ""

    init(target: ReaderTarget) {
        self.target = target
        _page = State(initialValue: target.page)
        _current = State(initialValue: target.rowid)
        _showsHits = State(initialValue: !target.query.isEmpty || target.nearest != nil)
    }

    private var book: Book? { model.booksByID[target.bookID].flatMap { target.key == nil || target.key == $0.key ? $0 : nil } }
    /// The book is behind the password: nothing of it may stay on screen.
    private var isLocked: Bool { model.isLocked(target.bookID) }
    private var currentHit: PageHit? { hits.first { $0.id == current } ?? leaves.first { $0.id == current } }

    /// The book's PDF, when the page asked for is one of its pages and the file is there.
    private var pdf: URL? {
        guard let book, let library = model.library, currentHit?.isPDFPage ?? true, let file = book.mainPDF else { return nil }
        let url = LibraryLocation.url(file, in: library)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var body: some View {
        Group { if isLocked { Color.clear } else { reader } }
            .onChange(of: isLocked, initial: true) { _, isLocked in
                guard isLocked else { return }
                voice.stop()
                dismiss()
            }
    }

    private var reader: some View {
        HStack(spacing: 0) {
            if showsHits, !hits.isEmpty {
                HitsSlip(hits: hits, current: $current, heading: found)
                    .padding(.top, Self.headRoom)
                    .frame(width: HitsSlip.width)
                    .background(.regularMaterial)
                    .transition(.move(edge: .leading))
            }
            room
            if showsNotes, pdf != nil {
                NotesSlip(notes: notes)
                    .padding(.top, Self.headRoom)
                    .frame(width: NotesSlip.width)
                    .background(.regularMaterial)
                    .transition(.move(edge: .trailing))
            }
        }
        .tint(House.accent)
        .background { RoomBackdrop(scene: scene, picture: picture) }
        .ignoresSafeArea()
        .navigationTitle(book?.title ?? "Zetesis")
        .onExitCommand {
            menuAt = nil
            notes.isPlacing = false
            notes.close()
        }
        .onDisappear {
            notes.leave()
            voice.stop()
        }
        .onChange(of: pdf) { voice.stop() }
        .onChange(of: model.voices.speed) { voice.again() }
        .onChange(of: model.voices.chosen) { voice.again() }
        .onChange(of: current) { _, id in
            if let hit = hits.first(where: { $0.id == id }) { page = hit.page }
        }
        .task(id: picturePath) { picture = await RoomPicture.load(picturePath) }
        // Keyed on the index: a window restored at launch opens before the index does.
        .task(id: model.engine?.databaseURL) { await find() }
    }

    private var room: some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in toggleMenu(at: point) }
            pages
                .padding(.horizontal, margin)
                .padding(.top, max(margin, Self.headRoom))
                .padding(.bottom, margin + Self.footRoom)
            VStack(spacing: 6) {
                if notes.isPlacing {
                    Text("Click the page where the note belongs.").font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                }
                if isUnread {
                    Text("The index could not be read here.").font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                }
                if voice.foundNothing {
                    Text("There is no text to read on these pages.").font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                        .task {
                            try? await Task.sleep(for: Self.notice)
                            voice.forgetNothing()
                        }
                }
                if voice.isActive {
                    VoiceBar(voice: voice, comeBack: isAwayFromVoice ? { comeBack() } : nil)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                RoomFoot(title: book?.title ?? "", place: place, step: pdf != nil && layout != .scroll ? { turn($0) } : nil,
                         go: pdf != nil && count > 0 ? { go(toTyped: $0) } : nil, done: { notes.giveKeysToPages() }) {
                    if pdf != nil { NoteFoot(notes: notes, showsNotes: $showsNotes) }
                    if canReadAloud { VoiceFoot(voice: voice, start: readAloud) }
                }
            }
            .animation(reducesMotion ? nil : .spring(duration: 0.3), value: voice.isActive)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 9)
            if let menuAt {
                GeometryReader { geometry in
                    menu.onGeometryChange(for: CGSize.self, of: \.size) { menuSize = $0 }
                        .position(MenuPlace.middle(of: menuSize, at: menuAt, in: geometry.size))
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder private var pages: some View {
        if let book, model.library != nil {
            if let pdf {
                Lit(voice: voice) { light in
                    PDFReader(url: pdf, page: page, terms: target.terms, layout: layout, notes: notes,
                              onPage: { shown, pages in page = shown; count = pages },
                              onStep: { turn($0) },
                              onMargin: { point in
                                  toggleMenu(at: CGPoint(x: point.x + margin, y: point.y + max(margin, Self.headRoom)))
                              },
                              light: light,
                              onSpace: voice.isActive ? { voice.toggle() } : nil)
                }
                .overlay { NoteLayer(notes: notes, read: canReadAloud ? { readAloud() } : nil) }
                .onAppear { notes.onSaved = { count, before in wrote(count, in: pdf, of: book, sizedBefore: before) } }
            } else if let rowid = current ?? hits.first?.id {
                Sheet {
                    Lit(voice: voice) { light in
                        TextPage(rowid: rowid, terms: target.terms, light: leaves.firstIndex { $0.id == rowid }.flatMap { light?.part(on: $0 + 1) })
                    }
                }
            } else if book.pages > 0 {
                // No PDF and no search (an EPUB opened from its header): its first indexed page.
                Sheet { TextPage(rowid: PageID.range(of: book.id).lowerBound, terms: target.terms) }
            } else {
                Sheet { ContentUnavailableView("No file to read", systemImage: "doc.questionmark") }
            }
        } else {
            Sheet { ContentUnavailableView("The library’s disk is not connected", systemImage: "externaldrive") }
        }
    }

    private var menu: some View {
        RoomMenu(layout: $layout, scene: $scene, margin: $margin, picturePath: $picturePath, picture: picture,
                 hits: hits.isEmpty ? nil : $showsHits.animation(reducesMotion ? nil : .easeInOut(duration: 0.2)),
                 acrobat: book.flatMap { Acrobat.pdf(of: $0, in: model.library) }.map { file in { Acrobat.open(file) } },
                 finder: pdf.map { file in { NSWorkspace.shared.activateFileViewerSelecting([file]) } },
                 link: book.map { book in { OwnAddress.copy(book, page: page) } })
    }

    /// Where the reader is: the page, or the two pages that face one another.
    private var place: String {
        guard pdf != nil, count > 0 else { return String(localized: "p. \(page)") }
        let shown = Spread.pages(at: page, of: count, layout: layout)
        if shown.count == 1 { return String(localized: "p. \(shown.lowerBound) of \(count)") }
        return String(localized: "pp. \(shown.lowerBound)–\(shown.upperBound) of \(count)")
    }

    /// What the search found in this book; nothing to say where every page is listed.
    private var found: String? {
        let nearest = hits.count - wordHits
        if hits.isEmpty || listsEveryPage { return nil }
        if nearest == 0 { return String(localized: "Pages with matches: \(wordHits)") }
        if wordHits == 0 { return String(localized: "Nearest pages by meaning: \(nearest)") }
        return String(localized: "Pages with matches: \(wordHits) · nearest by meaning: \(nearest)")
    }

    /// The book's file has been written with its notes: the shelves show it, and the index is told that
    /// nothing else of the book has changed.
    private func wrote(_ count: Int, in file: URL, of book: Book, sizedBefore before: Int64) {
        model.noteDesk.noted(book.key, file: file, notes: count)
        model.tellSpotlightAgain()
        guard let library = model.library else { return }
        Task {
            do {
                try await EngineNotes.accept([EngineNotes.Noted(key: book.key, before: before)], library: library)
            } catch {
                // The book is read again at the next update: slower, and nothing is lost.
                Logger(subsystem: "com.tsevis.zetesis", category: "notes").error("\(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - The voice

    private var canReadAloud: Bool { model.voices.isOn && model.library != nil && (pdf != nil || (book?.pages ?? 0) > 0) }

    /// Reads from the words chosen, or else from the first page in view.
    private func readAloud() {
        menuAt = nil
        guard pdf != nil else { return readLeaves() }
        let place = notes.chosen ?? SpokenPlace(page: Spread.pages(at: page, of: count, layout: layout).lowerBound, offset: 0)
        notes.letGoOfWords()
        notes.giveKeysToPages()
        voice.onPage = { last, next in
            // Where the pages scroll they follow the voice by themselves.
            guard layout != .scroll, last.map({ Spread.pages(at: page, of: count, layout: layout).contains($0) }) ?? true else { return }
            page = next
        }
        voice.start(SpokenBook(count: count) { [notes] in notes.text(ofPage: $0) }, at: place, with: model.voices)
    }

    /// The same for a book without a PDF, whose pages are the index's.
    private func readLeaves() {
        guard let engine = model.engine, let book else { return }
        Task {
            guard let all = await ask({ try await engine.everyPage(of: book.id) }) else { return }
            let source = currentHit?.source ?? all.first?.source
            leaves = all.filter { $0.source == source }
            let shown = current ?? hits.first?.id
            let ids = leaves.map(\.id), start = ids.firstIndex { $0 == shown } ?? 0
            voice.onPage = { last, next in
                guard last.map({ ids[$0 - 1] == current }) ?? true else { return }
                show(leaf: next)
            }
            voice.start(SpokenBook(count: ids.count) { page in await ask { try await engine.pageText(rowid: ids[page - 1]) } },
                        at: SpokenPlace(page: start + 1, offset: 0), with: model.voices)
        }
    }

    private func show(leaf: Int) {
        guard leaves.indices.contains(leaf - 1) else { return }
        current = leaves[leaf - 1].id
        page = leaves[leaf - 1].page
    }

    /// The reader has turned to other pages while the voice reads on.
    private var isAwayFromVoice: Bool {
        guard let spoken = voice.page else { return false }
        if pdf == nil { return leaves.indices.contains(spoken - 1) && leaves[spoken - 1].id != current }
        // In one column the page before or after may well be in view too.
        return layout == .scroll ? abs(page - spoken) > 1 : !Spread.pages(at: page, of: count, layout: layout).contains(spoken)
    }

    private func comeBack() {
        guard let spoken = voice.page else { return }
        if pdf == nil { show(leaf: spoken) } else { page = spoken }
    }

    private func turn(_ direction: Int) {
        menuAt = nil
        page = Spread.step(from: page, by: direction, of: count, layout: layout)
    }

    /// Goes to the page the reader typed on the slip; false where what was typed is no page.
    private func go(toTyped typed: String) -> Bool {
        guard let asked = PageEntry.page(typed: typed, of: count) else { return false }
        menuAt = nil
        page = asked
        return true
    }

    private func toggleMenu(at point: CGPoint) {
        withAnimation(reducesMotion ? nil : .spring(duration: 0.22)) { menuAt = menuAt == nil ? point : nil }
    }

    /// What the index answers; the reader is told when it does not.
    private func ask<Answer: Sendable>(_ question: @MainActor () async throws -> Answer) async -> Answer? {
        let answer = await model.reading(question)
        if answer == nil, !Task.isCancelled { isUnread = true }
        return answer
    }

    private func find() async {
        guard let engine = model.engine else { return }
        isUnread = false
        if count == 0 { count = book?.pages ?? 0 }
        if target.query.isEmpty && target.nearest == nil && book?.mainPDF == nil {
            hits = await ask { try await engine.everyPage(of: target.bookID) } ?? []
            wordHits = 0
            listsEveryPage = true
            showsHits = true
            return
        }
        // Pages with the words first, then the pages nearest in meaning that are not among them.
        let words = target.query.isEmpty ? []
            : await ask { try await engine.allPages(book: target.bookID, query: target.query) } ?? []
        let shown = Set(words.map(\.id))
        let near = (target.nearest ?? []).filter { !shown.contains($0) }
        wordHits = words.count
        hits = words + (await ask { try await engine.pages(ids: near) } ?? [])
    }
}

/// Draws its content again for every word the voice says, and nothing else of the room.
private struct Lit<Content: View>: View {
    let voice: ReadingVoice
    @ViewBuilder let content: (SpokenLight?) -> Content

    var body: some View { content(voice.light) }
}

/// The pages a search found in the book, in a slip at the side of the room.
private struct HitsSlip: View {
    static let width: CGFloat = 250
    let hits: [PageHit]
    @Binding var current: PageHit.ID?
    let heading: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let heading {
                Text(heading).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.bottom, 6)
            }
            List(hits, selection: $current) { hit in
                VStack(alignment: .leading, spacing: 2) {
                    Text("p. \(hit.page)").font(.callout.bold())
                    Text(hit.snippet.attributed).font(.caption).lineLimit(4)
                }
                .tag(hit.id)
            }
            .scrollContentBackground(.hidden)
        }
    }
}

/// A sheet of paper on the room's table, for what is not a PDF.
private struct Sheet<Content: View>: View {
    private static var width: CGFloat { 780 }
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: Self.width, maxHeight: .infinity)
            .background(Color(white: 0.985))
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            .environment(\.colorScheme, .light)
    }
}

/// For books without a PDF (md, EPUB, text): the indexed text of the page, highlighted.
struct TextPage: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let rowid: Int64
    let terms: [String]
    /// What the voice is saying on this page.
    var light: SpokenLight.Part?
    @State private var text = AttributedString()
    @State private var raw = ""
    private static let sheet = "sheet"

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                Text(lit)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(32)
                    .id(Self.sheet)
            }
            .onChange(of: light?.sentence) { _, sentence in
                guard let sentence, !raw.isEmpty else { return }
                // As far down the sheet as down the window: the sentence is in view wherever it stands.
                let down = Double(sentence.location) / Double(raw.utf16.count)
                withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.5)) { scroll.scrollTo(Self.sheet, anchor: UnitPoint(x: 0.5, y: down)) }
            }
        }
        .task(id: "\(rowid)#\(model.engine?.databaseURL.path ?? "")") {
            guard let engine = model.engine else { return }
            let found = await model.reading { try await engine.pageText(rowid: rowid) }
            guard !Task.isCancelled else { return }
            raw = found ?? ""
            text = found == nil ? AttributedString(String(localized: "The index could not be read here.")) : Self.highlight(raw, terms: terms)
        }
    }

    private var lit: AttributedString {
        var result = text
        for (part, strength) in [(light?.sentence, 0.16), (light?.word, 0.36)] {
            guard let part, let letters = Range(part, in: raw), let range = Range(letters, in: result) else { continue }
            result[range].backgroundColor = House.accent.opacity(strength)
        }
        return result
    }

    static func highlight(_ raw: String, terms: [String]) -> AttributedString {
        var result = AttributedString(raw)
        for term in terms where !term.isEmpty {
            var searchRange = raw.startIndex..<raw.endIndex
            while let found = raw.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
                if let range = Range(found, in: result) {
                    result[range].backgroundColor = House.accent.opacity(0.18)
                    result[range].inlinePresentationIntent = .stronglyEmphasized
                }
                searchRange = found.upperBound..<raw.endIndex
            }
        }
        return result
    }
}
