import SwiftUI

/// The shop window: books the library lacks, for one topic at a time, dressed for the season.
struct ShopWindowView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        content.task(id: Weighing(books: model.booksRevision, library: model.library, isReady: model.desk.hasLooked, hasVectors: model.desk.hasVectors)) {
            guard await Passage.isOver() else { return }
            await model.weighTheWindow()
        }
    }

    @ViewBuilder
    private var content: some View {
        if !model.isWindowReady {
            // The shop is there from the first moment; its window is still empty.
            WindowStage(season: Season(.now), name: "", plan: .empty) { _, _ in EmptyView() } bell: { _, _ in EmptyView() }
                .overlay { ProgressView("Choosing the books…").padding(18).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) }
        } else if let topic = model.windowTopic {
            let plan = model.windowPlan(for: topic)
            stage(topic, plan)
            .task(id: Question(topic: topic, words: model.windowWords(for: topic), isOnline: model.window.isOnline, books: model.booksRevision)) {
                guard await Passage.isOver() else { return }
                await model.lookInTheWindow(for: topic)
            }
            .task(id: plan.books.map(\.id) + [model.window.isOnline ? "on" : "off"]) { await model.window.lookForCovers(of: plan.books) }
        } else {
            ContentUnavailableView("The Window Is Empty", systemImage: "storefront",
                                   description: Text("It fills once your library has books and topics."))
        }
    }

    private struct Weighing: Hashable {
        let books: Int, library: URL?, isReady: Bool, hasVectors: Bool
    }

    private struct Question: Hashable {
        let topic: String, words: [String], isOnline: Bool, books: Int
    }

    private func stage(_ topic: String, _ plan: WindowPlan) -> some View {
        let service = model.window.service
        return WindowStage(season: Season(.now), name: Topic.displayName(topic), plan: plan, began: service.began) { book, room in
            LiveCover(book: book, room: room)
        } bell: { scale, isNight in
            if !plan.books.isEmpty {
                ShopBell(plan: plan, isBusy: service.isBusy, isLooking: model.window.isLooking, rings: service.rings, isNight: isNight, scale: scale) {
                    model.ringForBooks(isStill: reducesMotion)
                }
            }
        }
        .onDisappear { service.stop() }
        .onChange(of: plan.books, initial: true) { model.window.stand(plan.books, for: topic) }
        .contentShape(Rectangle())
        .onTapGesture { model.window.chosen = nil }
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                if !model.window.isOnline {
                    WindowInvitation(title: "Free books and covers from the internet", text: WindowDesk.promise) {
                        Button("Turn On") { model.window.isOnline = true }.buttonStyle(.borderedProminent)
                    }
                } else if model.window.asksAboutOwnBooks == nil {
                    WindowInvitation(title: WindowDesk.ownBooksTitle, text: WindowDesk.ownBooksPromise) {
                        Button("No, Thanks") { model.window.asksAboutOwnBooks = false }
                        Button("Allow") { model.window.asksAboutOwnBooks = true }.buttonStyle(.borderedProminent)
                    }
                }
                WindowNotices(emptyText: plan.books.isEmpty ? "Nothing for this topic that Zetesis is sure of." : nil)
            }
        }
        .animation(.smooth(duration: 0.4), value: plan)
    }
}

/// Over the window: what is asked about its topic, and the next books.
struct WindowTools: View {
    @Environment(LibraryModel.self) private var model
    @State private var isEditingWords = false
    @State private var draft = ""

    var body: some View {
        if model.isWindowReady, let topic = model.windowTopic {
            let window = model.window
            if window.isOnline {
                Button {
                    draft = model.windowWords(for: topic).joined(separator: ", ")
                    isEditingWords = true
                } label: {
                    Label { Text(verbatim: model.windowWords(for: topic).joined(separator: " · ")).lineLimit(1) } icon: { Image(systemName: "globe") }
                }
                .help("The words Zetesis asks Open Library and the Internet Archive with")
                .popover(isPresented: $isEditingWords, arrowEdge: .bottom) { wordsEditor(topic) }
            }
            if window.before[topic]?.isEmpty == false {
                Button("Previous Books", systemImage: "arrow.uturn.backward") { window.turnBack(topic, in: model.library) }
                    .disabled(window.service.isBusy)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Brings back the books that were in the window before")
            }
        }
    }

    private func wordsEditor(_ topic: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Words to Ask With").font(.headline)
            TextField("Words", text: $draft).frame(width: 300).onSubmit { ask(topic) }
            Text("Part them with commas.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Zetesis Picks") {
                    model.window.ownWords[topic] = nil
                    isEditingWords = false
                }
                Spacer()
                Button("Ask") { ask(topic) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }

    private func ask(_ topic: String) {
        let words = draft.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        model.window.ownWords[topic] = words.isEmpty ? nil : words
        isEditingWords = false
    }
}

/// Asks before anything goes out to the internet.
private struct WindowInvitation<Buttons: View>: View {
    let title: LocalizedStringKey, text: LocalizedStringKey
    @ViewBuilder let buttons: Buttons

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "globe").font(.title2).foregroundStyle(Paper.thread).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .padding(14)
        .frame(maxWidth: 680)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 14)
    }
}

extension WindowDesk {
    static let ownBooksTitle: LocalizedStringKey = "Better topics from the librarians"
    static let ownBooksPromise: LocalizedStringKey =
        "Zetesis can now file your own books by the numbers librarians gave them. For this it asks Open Library with their titles, authors and ISBNs."
    /// What goes out and what does not, said wherever the internet is switched on.
    static let promise: LocalizedStringKey =
        "Zetesis asks Open Library and the Internet Archive with the topic’s words and the titles and authors of the books you lack. To file your own books by the numbers librarians gave them, it asks Open Library with their titles, authors and ISBNs. Your files, notes and searches stay here."
}

/// A cover that can be chosen.
private struct LiveCover: View {
    @Environment(LibraryModel.self) private var model
    let book: WindowBook
    let room: CGSize
    @State private var picture: NSImage?
    @State private var isHovered = false

    var body: some View {
        WindowCover(book: book, picture: picture, room: room, isChosen: model.window.chosen?.id == book.id)
            .scaleEffect(isHovered ? 1.04 : 1, anchor: .bottom)
            .animation(.snappy(duration: 0.18), value: isHovered)
            .onHover { isHovered = $0 }
            .onTapGesture { model.window.chosen = book }
            .help(Text(verbatim: "\(book.title)\n\(book.byline)"))
            .contextMenu {
                WindowBookMenu(book: book, copy: book.scan == nil ? nil : book)
                Button("Not Interested") { model.hideFromWindow(book) }
            }
            .task(id: "\(book.id)#\(model.window.covers[book.id] ?? -1)#\(model.window.isOnline)") { picture = await model.window.picture(of: book) }
    }
}
