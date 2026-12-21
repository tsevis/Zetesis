import PDFKit
import SwiftUI

/// A book open at a page, with the search's hits in a sidebar and the matched words highlighted.
struct ReaderView: View {
    @Environment(LibraryModel.self) private var model
    let target: ReaderTarget
    @State private var hits: [PageHit] = []
    /// How many of `hits` contain the words; the rest are near the search in meaning.
    @State private var wordHits = 0
    /// The sidebar lists every page of a book that has no PDF, opened without a search.
    @State private var listsEveryPage = false
    @State private var current: PageHit.ID?
    @State private var page: Int

    init(target: ReaderTarget) {
        self.target = target
        _page = State(initialValue: target.page)
        _current = State(initialValue: target.rowid)
    }

    private var book: Book? { model.booksByID[target.bookID] }
    private var currentHit: PageHit? { hits.first { $0.id == current } }

    var body: some View {
        NavigationSplitView {
            List(hits, selection: $current) { hit in
                VStack(alignment: .leading, spacing: 2) {
                    Text("p. \(hit.page)").font(.callout.bold())
                    Text(hit.snippet.attributed).font(.caption).lineLimit(4)
                }
                .tag(hit.id)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 260)
            .overlay {
                if hits.isEmpty {
                    Text(target.query.isEmpty && target.nearest == nil ? "No search" : "No matching pages")
                        .foregroundStyle(.secondary)
                }
            }
        } detail: {
            if let book, let library = model.library {
                if currentHit?.isPDFPage ?? true, let pdf = book.mainPDF,
                   FileManager.default.fileExists(atPath: LibraryLocation.url(pdf, in: library).path) {
                    PDFReader(url: LibraryLocation.url(pdf, in: library), page: page, terms: target.terms)
                } else if let rowid = current ?? hits.first?.id {
                    TextPage(rowid: rowid, terms: target.terms)
                } else if book.pages > 0 {
                    // No PDF and no search (an EPUB opened from its header): its first indexed page.
                    TextPage(rowid: PageID.range(of: book.id).lowerBound, terms: target.terms)
                } else {
                    ContentUnavailableView("No file to read", systemImage: "doc.questionmark")
                }
            } else {
                ContentUnavailableView("The library’s disk is not connected", systemImage: "externaldrive")
            }
        }
        .navigationTitle(book?.title ?? "Zetesis")
        .navigationSubtitle(subtitle)
        .toolbar {
            if let book, let pdf = Acrobat.pdf(of: book, in: model.library) {
                Button("Open in Acrobat", systemImage: "arrow.up.forward.app") { Acrobat.open(pdf) }.help("Open in Acrobat")
            }
        }
        .onChange(of: current) { _, id in
            if let hit = hits.first(where: { $0.id == id }) { page = hit.page }
        }
        // Keyed on the index: a window restored at launch opens before the index does.
        .task(id: model.engine?.databaseURL) {
            guard let engine = model.engine else { return }
            if target.query.isEmpty && target.nearest == nil && book?.mainPDF == nil {
                hits = (try? await engine.everyPage(of: target.bookID)) ?? []
                wordHits = 0
                listsEveryPage = true
                return
            }
            // Pages with the words first, then the pages nearest in meaning that are not among them.
            let words = target.query.isEmpty ? []
                : (try? await engine.allPages(book: target.bookID, query: target.query)) ?? []
            let shown = Set(words.map(\.id))
            let near = (target.nearest ?? []).filter { !shown.contains($0) }
            wordHits = words.count
            hits = words + ((try? await engine.pages(ids: near)) ?? [])
        }
    }

    private var subtitle: String {
        let nearest = hits.count - wordHits
        if hits.isEmpty || listsEveryPage { return String(localized: "p. \(page)") }
        if nearest == 0 { return String(localized: "Pages with matches: \(wordHits) · p. \(page)") }
        if wordHits == 0 { return String(localized: "Nearest pages by meaning: \(nearest) · p. \(page)") }
        return String(localized: "Pages with matches: \(wordHits) · nearest by meaning: \(nearest) · p. \(page)")
    }
}

/// PDFKit at a page, with every occurrence of the search terms on that page highlighted.
struct PDFReader: NSViewRepresentable {
    let url: URL
    let page: Int
    let terms: [String]

    final class Coordinator {
        var url: URL?
        var page = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ReaderPDFView {
        let view = ReaderPDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        return view
    }

    func updateNSView(_ view: ReaderPDFView, context: Context) {
        let state = context.coordinator
        if state.url != url {
            view.document = PDFDocument(url: url)
            state.url = url
            state.page = 0
        }
        guard state.page != page, let document = view.document,
              let pdfPage = document.page(at: min(max(page - 1, 0), document.pageCount - 1)) else { return }
        state.page = page
        let selections = Self.matches(of: terms, on: pdfPage)
        view.highlightedSelections = selections
        view.go(to: pdfPage)
        if let first = selections.first {
            view.reveal(first.bounds(for: pdfPage), on: pdfPage)
        }
    }

    /// Scrolls so the match sits in the middle of the view. Going to the match's own rectangle puts it
    /// at the top edge, under the window's title bar.
    static func center(_ match: CGRect, on page: PDFPage, in view: PDFView) {
        let visible = view.bounds.height / max(view.scaleFactor, 0.01)
        let margin = max(0, (visible - match.height) / 2)
        view.go(to: match.insetBy(dx: 0, dy: -margin), on: page)
    }

    /// Diacritic- and case-insensitive, like the search, so "μαιανδρος" finds "μαίανδρος".
    static func matches(of terms: [String], on page: PDFPage) -> [PDFSelection] {
        guard let text = page.string, !terms.isEmpty else { return [] }
        var selections: [PDFSelection] = []
        for term in terms where !term.isEmpty {
            var searchRange = text.startIndex..<text.endIndex
            while let found = text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
                if let selection = page.selection(for: NSRange(found, in: text)) {
                    selection.color = NSColor.systemYellow.withAlphaComponent(0.55)
                    selections.append(selection)
                }
                searchRange = found.upperBound..<text.endIndex
            }
        }
        return selections
    }
}

/// For books without a PDF (md, EPUB, text): the indexed text of the page, highlighted.
struct TextPage: View {
    @Environment(LibraryModel.self) private var model
    let rowid: Int64
    let terms: [String]
    @State private var text = AttributedString()

    var body: some View {
        ScrollView {
            Text(text)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: 720, alignment: .leading)
                .padding(32)
        }
        .task(id: "\(rowid)#\(model.engine?.databaseURL.path ?? "")") {
            let raw = (try? await model.engine?.pageText(rowid: rowid)) ?? ""
            text = Self.highlight(raw, terms: terms)
        }
    }

    static func highlight(_ raw: String, terms: [String]) -> AttributedString {
        var result = AttributedString(raw)
        for term in terms where !term.isEmpty {
            var searchRange = raw.startIndex..<raw.endIndex
            while let found = raw.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
                if let range = Range(found, in: result) {
                    result[range].backgroundColor = Color.yellow.opacity(0.4)
                    result[range].inlinePresentationIntent = .stronglyEmphasized
                }
                searchRange = found.upperBound..<raw.endIndex
            }
        }
        return result
    }
}

/// A PDFView that puts a match in its middle once it has a size. A new reader window is laid out
/// after updateNSView, and a jump made before that is lost: the view opens at the top of the page.
final class ReaderPDFView: PDFView {
    private var pending: (match: CGRect, page: PDFPage)?

    func reveal(_ match: CGRect, on page: PDFPage) {
        guard bounds.height > 0 else {
            pending = (match, page)
            return
        }
        Task { @MainActor in PDFReader.center(match, on: page, in: self) }
    }

    override func layout() {
        super.layout()
        guard let target = pending, bounds.height > 0 else { return }
        pending = nil
        Task { @MainActor in PDFReader.center(target.match, on: target.page, in: self) }
    }
}
