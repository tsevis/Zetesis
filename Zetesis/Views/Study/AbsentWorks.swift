import SwiftUI

/// In the part of today: papers of the last years that cite several of the library's and are not in it. OpenAlex tells
/// of them, once the person lets Zetesis ask.
struct JustOut: View {
    @Environment(LibraryModel.self) private var model
    @State private var isAsking = false
    let topic: String

    var body: some View {
        if model.shoots.isOnline {
            SearchState().selectionDisabled()
            FirstOf(model.newPapers(for: topic)) { NewPaperRow(paper: $0) }
        } else {
            Button("See What Has Just Come Out…", systemImage: "globe") { isAsking = true }.buttonStyle(.houseLink)
                .padding(.vertical, 6)
                .selectionDisabled()
                .popover(isPresented: $isAsking, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(ShootDesk.promise).fixedSize(horizontal: false, vertical: true)
                        Button("Turn On") { (model.shoots.isOnline, isAsking) = (true, false) }.buttonStyle(.borderedProminent)
                    }
                    .frame(width: 340)
                    .padding(16)
                }
        }
    }
}

/// The works that papers of the course cite and the library does not have.
struct MissingFromCourse: View {
    let works: [MissingWorks.Work]

    var body: some View {
        if !works.isEmpty {
            Section { FirstOf(works) { MissingWorkRow(work: $0) } } header: { PartTitle("Missing from the Course") }
        }
    }
}

/// The first few, and the rest when they are asked for.
private struct FirstOf<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let row: (Item) -> Row
    @State private var showsAll = false

    private static var few: Int { 3 }

    init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) { (self.items, self.row) = (items, row) }

    var body: some View {
        ForEach(showsAll ? items[...] : items.prefix(Self.few)) { row($0).selectionDisabled() }
        if items.count > Self.few && !showsAll {
            Button("See All \(items.count)") { showsAll = true }.buttonStyle(.houseLink).padding(.vertical, 4).selectionDisabled()
        }
    }
}

/// How far the search for new papers is, or why there are none.
private struct SearchState: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        let shoots = model.shoots
        if let progress = shoots.progress {
            HStack(spacing: 10) {
                ProgressView(value: progress).frame(width: 110)
                Text("Asking OpenAlex what has just come out…").foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } else if let trouble = shoots.trouble {
            HStack(spacing: 10) {
                Label(trouble, systemImage: "exclamationmark.triangle").lineLimit(3)
                Button("Try Again") { model.lookForShoots(anew: true) }.controlSize(.small)
            }
            .padding(.vertical, 4)
        }
    }
}

private struct NewPaperRow: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let paper: Shoot

    var body: some View {
        let sources = model.sources(of: paper)
        AbsentRow(title: paper.title, byline: paper.byline, about: paper.about, isWanted: model.isWanted(paper), answer: { model.answer(paper, $0) }) {
            if case .failed(let why) = model.shoots.downloads[paper.id] {
                Text(why).font(.system(size: 12)).foregroundStyle(.red).lineLimit(2).help(Text(verbatim: why))
            } else {
                HStack(spacing: 8) {
                    Text("Just Out").font(.system(size: 12, weight: .medium)).foregroundStyle(House.accent)
                    SourcesMenu(title: "Of your papers, it cites: \(sources.count)", books: sources)
                }
            }
        } bring: {
            bring
        }
    }

    @ViewBuilder
    private var bring: some View {
        switch model.shoots.downloads[paper.id] {
        case .running:
            ProgressView().controlSize(.small)
            Button("Stop") { model.shoots.stopDownload(paper) }
        case .done(let file):
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        case .failed, nil:
            if !paper.arxiv.isEmpty {
                Button("Download the PDF…") { model.shoots.startDownload(paper) }.help("Brings it from arXiv, where it is free")
            } else if let page = paper.page {
                Button("To Its Page") { openURL(page) }.help("Opens its page in your browser")
            }
        }
    }
}

private struct MissingWorkRow: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    let work: MissingWorks.Work

    var body: some View {
        let own = work.work
        AbsentRow(title: own.title, byline: [own.author, own.year].filter { !$0.isEmpty }.joined(separator: " · "),
                  isWanted: work.isWanted, answer: { model.answer(work, $0) }) {
            SourcesMenu(title: "Your papers that cite it: \(work.citing.count)", books: work.citing.compactMap { model.booksByID[$0] })
        } bring: {
            if let address = ScholarSearch.address(title: own.title, author: own.author) {
                Button("Look for It") { openURL(address) }.help("Opens Google Scholar in your browser")
            }
        }
    }
}

/// A work the library does not have: what it is, why it is here, and what the person says to it.
private struct AbsentRow<Reason: View, Bring: View>: View {
    let title: String, byline: String
    /// Its abstract, where it is known.
    var about = ""
    let isWanted: Bool
    let answer: (StudyRecord.Answer?) -> Void
    @ViewBuilder let reason: Reason
    /// How one comes to it.
    @ViewBuilder let bring: Bring
    @State private var isOpen = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if about.isEmpty { heading } else {
                    Button { isOpen = true } label: { heading.contentShape(Rectangle()) }.buttonStyle(.plain).help("What It Is About")
                        .popover(isPresented: $isOpen, arrowEdge: .bottom) { abstract }
                }
                if !byline.isEmpty { Text(verbatim: byline).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                reason
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                bring
                Button { answer(isWanted ? nil : .wanted) } label: { Label("I Want It", systemImage: isWanted ? "checkmark" : "plus") }
                    .accessibilityAddTraits(isWanted ? .isSelected : [])
                Button("No") { answer(.no) }.help("It does not come back. ⌘Z takes this back.")
            }
            .controlSize(.small)
            .fixedSize()
        }
        .padding(12)
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
        .padding(.vertical, 3)
        .listRowSeparator(.hidden)
        .contextMenu { Button("Copy the Title") { PaperPasteboard.copy(title) } }
    }

    private var heading: some View {
        Text(title).font(.system(size: 15, weight: .medium, design: .serif)).lineLimit(2).multilineTextAlignment(.leading)
    }

    private var abstract: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 15, weight: .semibold, design: .serif))
                Text(about).lineSpacing(3)
            }
            .textSelection(.enabled)
            .padding(16)
        }
        .frame(width: 420)
        .frame(maxHeight: 340)
    }
}

/// How many papers of the library something has to do with: a click names them, and goes to one.
struct SourcesMenu: View {
    @Environment(LibraryModel.self) private var model
    let title: LocalizedStringKey
    let books: [Book]

    var body: some View {
        Menu {
            ForEach(books) { book in Button(model.paperTitle(book)) { model.showPaper(book) } }
        } label: {
            Text(title).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).underline(pattern: .dot)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("See which they are")
    }
}

extension ShootDesk {
    /// What goes out and what does not, said wherever this is switched on.
    static let promise: LocalizedStringKey =
        "Zetesis asks OpenAlex, an open catalogue of papers, which ones cite yours. For this it sends the numbers (DOI) of your papers, and the titles of those it does not find by a number. Your files, notes and searches stay here. Free pages come from arXiv, one at a time, when you ask."
}
