import PDFKit
import SwiftUI

/// PDFKit at a page, in one of the room's layouts, with the search terms on that page highlighted.
/// Nothing is drawn round the pages: the room shows there.
struct PDFReader: NSViewRepresentable {
    let url: URL
    let page: Int
    let terms: [String]
    let layout: PageLayout
    /// The reader's pencil case for this book.
    let notes: NoteBook
    /// The page the view has come to by itself, and how many the file has.
    let onPage: (Int, Int) -> Void
    /// A step asked for from the keyboard: forward or back.
    let onStep: (Int) -> Void
    /// A click beside the pages, measured from the view's top left corner.
    let onMargin: (CGPoint) -> Void
    /// What the voice is saying, to be lit on the page.
    let light: SpokenLight?
    /// The space bar, while the voice is on; nil leaves it to the pages.
    let onSpace: (() -> Void)?

    @MainActor final class Coordinator: NSObject, NSGestureRecognizerDelegate, @preconcurrency PDFViewDelegate {
        /// The addresses a book may send the reader to: another kind could start a program.
        private static let schemes: Set = ["http", "https", "mailto"]

        var url: URL?
        var page = 0
        var layout: PageLayout?
        var onPage: ((Int, Int) -> Void)?
        var onMargin: ((CGPoint) -> Void)?
        var notes: NoteBook?
        weak var view: PDFView?

        /// Scrolling and PDFKit's own keys move the page too: the room is told, once the view has settled.
        @objc func pageChanged(_ note: Notification) {
            notes?.dismiss()
            guard let view = note.object as? PDFView, let document = view.document, let layout,
                  let current = view.currentPage else { return }
            let shown = document.index(for: current) + 1
            // The left page of a spread stands for the spread: it is no news when the room asked for the right one.
            guard !Spread.pages(at: shown, of: document.pageCount, layout: layout).contains(page) else { return }
            page = shown
            let count = document.pageCount
            Task { @MainActor in self.onPage?(shown, count) }
        }

        func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
            if Self.schemes.contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
        }

        @objc func selectionChanged(_ note: Notification) { notes?.selectionChanged() }

        /// The pages have moved under what the pencil case laid over them.
        @objc func moved(_ note: Notification) {
            // Scrolling is told of every scroll view in the app: only this book's own counts.
            guard let moved = note.object as? NSView, let view, moved === view || moved.isDescendant(of: view) else { return }
            notes?.dismiss()
        }

        @objc func clicked(_ click: NSClickGestureRecognizer) {
            guard let view = click.view as? PDFView else { return }
            let point = click.location(in: view)
            guard view.page(for: point, nearest: false) == nil else { notes?.click(point); return }
            onMargin?(CGPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y))
        }

        /// A click beside the pages is the room's, and one on a note or for a note the pencil case's;
        /// any other click on a page selects text as ever.
        func gestureRecognizerShouldBegin(_ gesture: NSGestureRecognizer) -> Bool {
            guard let view = gesture.view as? PDFView else { return false }
            let point = gesture.location(in: view)
            return view.page(for: point, nearest: false) == nil || (notes?.wants(point) ?? false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ReaderPDFView {
        let view = ReaderPDFView()
        view.autoScales = true
        view.displaysPageBreaks = true
        view.pageShadowsEnabled = true
        view.backgroundColor = .clear
        let click = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.clicked))
        click.delegate = context.coordinator
        click.delaysPrimaryMouseButtonEvents = false
        view.addGestureRecognizer(click)
        context.coordinator.view = view
        view.delegate = context.coordinator
        let centre = NotificationCenter.default
        centre.addObserver(context.coordinator, selector: #selector(Coordinator.pageChanged), name: .PDFViewPageChanged, object: view)
        centre.addObserver(context.coordinator, selector: #selector(Coordinator.selectionChanged), name: .PDFViewSelectionChanged, object: view)
        centre.addObserver(context.coordinator, selector: #selector(Coordinator.moved), name: .PDFViewScaleChanged, object: view)
        centre.addObserver(context.coordinator, selector: #selector(Coordinator.moved), name: NSScrollView.didLiveScrollNotification, object: nil)
        return view
    }

    static func dismantleNSView(_ view: ReaderPDFView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    func updateNSView(_ view: ReaderPDFView, context: Context) {
        let state = context.coordinator
        state.onPage = onPage
        state.onMargin = onMargin
        state.notes = notes
        view.onStep = layout == .scroll ? nil : onStep
        view.onSpace = onSpace
        defer { view.light(light) }
        if state.url != url {
            view.document = PDFDocument(url: url)
            view.clearSurround()
            notes.attach(view, file: url)
            state.url = url
            state.page = 0
            if let count = view.document?.pageCount { Task { @MainActor in onPage(page, count) } }
        }
        let isNewLayout = state.layout != layout
        if isNewLayout {
            state.layout = layout
            view.lay(layout)
        }
        guard state.page != page || isNewLayout, let document = view.document, document.pageCount > 0,
              let pdfPage = document.page(at: min(max(page - 1, 0), document.pageCount - 1)) else { return }
        let isTurn = state.page != 0 && !isNewLayout
        state.page = page
        let selections = Self.matches(of: terms, on: pdfPage)
        view.matches = selections
        if isTurn { view.fade() }
        view.go(to: pdfPage)
        // In the scrolling layout a match may be far down its page; in the others the whole page is in view.
        if layout == .scroll, let first = selections.first {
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

/// A PDFView for the reading room. It puts a match in its middle once it has a size: a new reader
/// window is laid out after updateNSView, and a jump made before that is lost.
final class ReaderPDFView: PDFView {
    private static let turn = 0.16
    private static let sentenceInk = NSColor(House.accent).withAlphaComponent(0.2), wordInk = NSColor(House.accent).withAlphaComponent(0.42)
    /// Where a spoken sentence comes to in the scrolling layout, from the top, and how near an edge it may be before.
    private static let eyeLine = 0.22, edge = 0.1, glide = 0.6
    private static let leftArrow: UInt16 = 123, rightArrow: UInt16 = 124, space: UInt16 = 49
    private var pending: (match: CGRect, page: PDFPage)?
    /// Set when the arrows and the space bar turn pages; nil leaves them to PDFKit.
    var onStep: ((Int) -> Void)?
    var onSpace: (() -> Void)?
    /// The words of the search on the page shown.
    var matches: [PDFSelection] = [] { didSet { relight() } }
    /// What the voice is saying.
    private var lit: SpokenLight?
    private var sentence: [PDFSelection] = [], word: [PDFSelection] = []

    func lay(_ layout: PageLayout) {
        switch layout {
        case .one:
            displayMode = .singlePage
        case .two:
            displayMode = .twoUp
            displaysAsBook = true
        case .scroll:
            displayMode = .singlePageContinuous
        }
        autoScales = true
    }

    /// PDFKit paints grey behind its pages in a scroll view of its own.
    func clearSurround() {
        for case let scroll as NSScrollView in subviews { scroll.drawsBackground = false }
    }

    /// The next page comes up through the last, as a slide dissolves.
    func fade() {
        wantsLayer = true
        let change = CATransition()
        change.type = .fade
        change.duration = Self.turn
        layer?.add(change, forKey: "turn")
    }

    func reveal(_ match: CGRect, on page: PDFPage) {
        guard bounds.height > 0 else {
            pending = (match, page)
            return
        }
        Task { @MainActor in PDFReader.center(match, on: page, in: self) }
    }

    // MARK: - The voice

    /// Lights the sentence being said, and its word a little more. Where the pages scroll they follow it, unless
    /// the reader has gone to look elsewhere.
    func light(_ next: SpokenLight?) {
        guard next != lit else { return }
        if next?.sentence != lit?.sentence {
            let isFollowing = sentence.isEmpty || sentence.contains(where: isInView)
            sentence = selections(of: next?.sentence, in: Self.sentenceInk)
            if isFollowing, displayMode == .singlePageContinuous { follow() }
        }
        word = selections(of: next?.word, in: Self.wordInk)
        lit = next
        relight()
    }

    private func relight() { highlightedSelections = matches + sentence + word }

    private func selections(of ranges: [Int: NSRange]?, in ink: NSColor) -> [PDFSelection] {
        (ranges ?? [:]).sorted { $0.key < $1.key }.compactMap { page, range in
            let selection = document?.page(at: page - 1)?.selection(for: range)
            selection?.color = ink
            return selection
        }
    }

    private func place(of selection: PDFSelection) -> CGRect? {
        selection.pages.first.map { convert(selection.bounds(for: $0), from: $0) }
    }

    private func isInView(_ selection: PDFSelection) -> Bool { place(of: selection)?.intersects(bounds) ?? false }

    private func follow() {
        guard let place = sentence.first.flatMap(place), let documentView, let clip = documentView.enclosingScrollView?.contentView,
              !bounds.insetBy(dx: -bounds.width, dy: bounds.height * Self.edge).contains(place) else { return }
        let target = documentView.convert(place, from: self)
        var seen = clip.bounds
        seen.origin.y = documentView.isFlipped ? target.minY - seen.height * Self.eyeLine : target.maxY - seen.height * (1 - Self.eyeLine)
        let origin = clip.constrainBoundsRect(seen).origin
        NSAnimationContext.runAnimationGroup { change in
            change.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : Self.glide
            clip.animator().setBoundsOrigin(origin)
        }
        clip.enclosingScrollView?.reflectScrolledClipView(clip)
    }

    override func layout() {
        super.layout()
        guard let target = pending, bounds.height > 0 else { return }
        pending = nil
        Task { @MainActor in PDFReader.center(target.match, on: target.page, in: self) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == Self.space, let onSpace { return onSpace() }
        guard let onStep else { return super.keyDown(with: event) }
        switch event.keyCode {
        case Self.leftArrow: onStep(-1)
        case Self.rightArrow, Self.space: onStep(1)
        default: super.keyDown(with: event)
        }
    }
}
