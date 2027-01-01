import OSLog
import PDFKit
import SwiftUI

/// The colours of the reader's markers.
enum NoteColour: String, CaseIterable, Identifiable {
    case yellow, green, pink, blue

    var id: String { rawValue }

    var ink: NSColor {
        switch self {
        case .yellow: NSColor(srgbRed: 1, green: 0.90, blue: 0.25, alpha: 1)
        case .green: NSColor(srgbRed: 0.55, green: 0.90, blue: 0.45, alpha: 1)
        case .pink: NSColor(srgbRed: 1, green: 0.58, blue: 0.74, alpha: 1)
        case .blue: NSColor(srgbRed: 0.50, green: 0.78, blue: 1, alpha: 1)
        }
    }

    var name: String {
        switch self {
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .pink: String(localized: "Pink")
        case .blue: String(localized: "Blue")
        }
    }
}

/// The reader's pencil case for the book on the table: marks the chosen words, sticks notes on the
/// page, opens the notes that are there (whoever made them), and writes them all into the book's file.
@MainActor @Observable
final class NoteBook {
    enum Saving: Equatable { case clean, changed, saving, failed }

    /// A note with its card open.
    struct Open {
        let note: PDFAnnotation
        /// Where the note is in the view, measured from the top left.
        let anchor: CGRect
        /// The words under a mark.
        let quote: String
    }

    struct Line: Identifiable {
        let id: ObjectIdentifier
        let note: PDFAnnotation
        let page: Int
        let text: String
        let colour: Color
        let symbol: String
    }

    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "notes")
    private static let settle = Duration.milliseconds(350)
    private static let rest = Duration.milliseconds(1500)
    private static let noteSide: CGFloat = 22
    private static let quoteLength = 220

    /// Where the chosen words are, once the choosing has come to rest.
    private(set) var pick: CGRect?
    private(set) var open: Open?
    /// The next click on a page sticks a note there.
    var isPlacing = false
    private(set) var canWrite = false
    private(set) var saving = Saving.clean
    private(set) var lines: [Line] = []
    /// Told, each time the file has been written, how many notes it holds and the size it had before.
    @ObservationIgnored var onSaved: ((Int, Int64) -> Void)?
    @ObservationIgnored private weak var view: PDFView?
    @ObservationIgnored private var document: PDFDocument?
    @ObservationIgnored private var file: URL?
    @ObservationIgnored private var journal = NoteJournal()
    /// The pages of the book the journal is about: a file with another number of them is another book.
    @ObservationIgnored private var pages = 0
    /// The save in progress, and what it writes.
    @ObservationIgnored private var running: (save: NoteSave, batch: NoteJournal.Batch)?
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var resting: Task<Void, Never>?
    /// A note just stuck on the page, with nothing written on it yet.
    @ObservationIgnored private weak var fresh: PDFAnnotation?

    private let drafts: NoteDrafts?

    init(drafts: NoteDrafts? = nil) {
        self.drafts = drafts
        // Quitting does not wait for the rest after a change: what is unwritten is written now.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
        // The disk may be back.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tryAgain() }
        }
    }

    /// The book has been opened, or opened anew after its disk was away: notes that are not in the file yet
    /// are put on the new pages.
    func attach(_ view: PDFView, file: URL) {
        close()
        if let old = self.file, old != file { finish(old) }
        let written = running?.batch
        if let written, end(), let document = view.document, document.pageCount == pages {
            // The file may have been opened just before these were put in it.
            written.changes.forEach { $0.apply(to: document) }
        }
        self.view = view
        self.file = file
        document = view.document
        canWrite = view.document.map { NoteSaver.canWrite($0, at: file) } ?? false
        (pick, open, isPlacing, fresh) = (nil, nil, false, nil)
        if journal.isEmpty {
            journal = NoteJournal()
            pages = document?.pageCount ?? 0
            saving = .clean
            list()
        } else if let document, document.pageCount == pages {
            journal = journal.moved(to: document)
            changed()
        } else {
            saving = .failed
            list()
        }
    }

    /// Another file comes on the table: the notes of the last one are not its own.
    private func finish(_ old: URL) {
        flush()
        if !journal.isEmpty { Self.log.error("notes left unwritten: \(old.lastPathComponent, privacy: .private)") }
        journal = NoteJournal()
    }

    /// The keys are the pages' again, after something was typed elsewhere in the room.
    func giveKeysToPages() {
        guard let view else { return }
        view.window?.makeFirstResponder(view)
    }

    // MARK: - For the voice

    /// Where the chosen words begin.
    var chosen: SpokenPlace? {
        guard let view, let document, let selection = view.currentSelection, let page = selection.pages.first,
              selection.numberOfTextRanges(on: page) > 0 else { return nil }
        return SpokenPlace(page: document.index(for: page) + 1, offset: selection.range(at: 0, on: page).location)
    }

    func letGoOfWords() {
        view?.clearSelection()
        pick = nil
    }

    func text(ofPage page: Int) -> String? { document?.page(at: page - 1)?.string }

    // MARK: - Choosing words

    func selectionChanged() {
        settling?.cancel()
        pick = nil
        guard canWrite, let selection = view?.currentSelection, !(selection.string ?? "").isEmpty else { return }
        settling = Task {
            try? await Task.sleep(for: Self.settle)
            guard !Task.isCancelled, let view, let selection = view.currentSelection, let page = selection.pages.first else { return }
            pick = place(selection.bounds(for: page), on: page, in: view)
        }
    }

    /// Marks the chosen words; `writing` opens the mark's card at once, for a note about them.
    func mark(_ colour: NoteColour, as kind: PDFAnnotationSubtype = .highlight, writing: Bool = false) {
        guard canWrite, let view, let selection = view.currentSelection else { return }
        let made = selection.pages.compactMap { page -> PDFAnnotation? in
            let lines = selection.selectionsByLine().filter { $0.pages.contains(page) }
                .map { $0.bounds(for: page) }.filter { !$0.isEmpty }
            guard !lines.isEmpty else { return nil }
            let box = NoteKind.bounds(of: lines)
            let note = PDFAnnotation(bounds: box, forType: kind, withProperties: nil)
            note.color = colour.ink
            note.quadrilateralPoints = NoteKind.corners(of: lines, in: box).map { NSValue(point: $0) }
            add(note, to: page)
            return note
        }
        view.clearSelection()
        pick = nil
        guard let first = made.first else { return }
        changed()
        if writing { show(first) }
    }

    // MARK: - Clicks on the page

    /// Whether a click at this point of the view is the pencil case's, and not the start of a selection.
    func wants(_ point: CGPoint) -> Bool {
        guard let view, let page = view.page(for: point, nearest: false) else { return false }
        return isPlacing || open != nil || note(at: view.convert(point, to: page), on: page) != nil
    }

    func click(_ point: CGPoint) {
        guard let view, let page = view.page(for: point, nearest: false) else { return }
        let at = view.convert(point, to: page)
        if isPlacing, canWrite {
            isPlacing = false
            stick(at, on: page)
        } else if let note = note(at: at, on: page), note !== open?.note {
            close()
            show(note)
        } else {
            close()
        }
    }

    private func note(at point: CGPoint, on page: PDFPage) -> PDFAnnotation? {
        page.annotation(at: point).flatMap { NoteKind.isNote($0.type ?? "") ? $0 : nil }
    }

    private func stick(_ point: CGPoint, on page: PDFPage) {
        let half = Self.noteSide / 2
        let note = PDFAnnotation(bounds: CGRect(x: point.x - half, y: point.y - half, width: Self.noteSide, height: Self.noteSide),
                                 forType: .text, withProperties: nil)
        note.color = NoteColour.yellow.ink
        add(note, to: page)
        fresh = note
        show(note)
    }

    /// Named, so that it is found again in the file whatever else has been done to it.
    private func add(_ note: PDFAnnotation, to page: PDFPage) {
        note.setValue(NoteRecord.ours + UUID().uuidString, forAnnotationKey: .name)
        sign(note)
        page.addAnnotation(note)
        journal.add(note)
    }

    // MARK: - A note's card

    func show(_ note: PDFAnnotation) {
        guard let view, let page = note.page else { return }
        pick = nil
        open = Open(note: note, anchor: place(note.bounds, on: page, in: view), quote: quote(of: note))
    }

    func write(_ text: String) {
        guard canWrite, let note = open?.note, note.contents ?? "" != text else { return }
        journal.touch(note)
        note.contents = text
        sign(note)
        saving = .changed
    }

    func tint(_ colour: NoteColour) {
        guard canWrite, let note = open?.note else { return }
        journal.touch(note)
        note.color = colour.ink
        sign(note)
        redraw(note)
        saving = .changed
    }

    func remove() {
        guard canWrite, let note = open?.note else { return }
        open = nil
        journal.takeOff(note)
        note.page?.removeAnnotation(note)
        changed()
    }

    /// Puts the card away. A stuck note whose words were all taken out is nothing, and comes off the page. One
    /// that was empty before stays: the file may have words on it that this window has not seen.
    func close() {
        guard let note = open?.note else { return }
        open = nil
        let isEmpty = (note.contents ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if canWrite, isEmpty, note === fresh {
            // One that was never written on leaves the file as it was.
            journal.forget(note)
            note.page?.removeAnnotation(note)
        } else if canWrite, note.type == "Text", journal.wasEmptied(note) {
            journal.takeOff(note)
            note.page?.removeAnnotation(note)
        }
        fresh = nil
        guard saving == .changed else { return }
        if journal.isEmpty, running == nil {
            saving = .clean
            list()
        } else {
            changed()
        }
    }

    /// The view has moved: what was placed over it is no longer where it was.
    func dismiss() {
        settling?.cancel()
        pick = nil
        close()
    }

    func go(to line: Line) {
        guard let view, let page = line.note.page else { return }
        close()
        view.go(to: line.note.bounds, on: page)
        Task {
            try? await Task.sleep(for: Self.settle)
            show(line.note)
        }
    }

    // MARK: - Writing the file

    private func changed() {
        saving = .changed
        list()
        resting?.cancel()
        resting = Task {
            try? await Task.sleep(for: Self.rest)
            guard !Task.isCancelled else { return }
            await save()
        }
    }

    /// Not while a card is open: its words are still being written. What is changed while the file is being
    /// written goes in with the next save.
    func save() async {
        guard saving == .changed || saving == .failed, running == nil, open == nil, !journal.isEmpty,
              let file else { return }
        let batch = journal.batch
        let save = NoteSave(batch.changes, pages: pages, to: file, drafts: drafts)
        (saving, running) = (.saving, (save, batch))
        _ = await Task.detached(priority: .userInitiated) { save.result() }.value
        // Another book may have been put on the table, or the app may be quitting: then it was seen to there.
        guard running?.save === save, end() else { return }
        if journal.isEmpty { saving = .clean } else { changed() }
    }

    /// Waits for the save in progress, and takes note of what it wrote. False when it failed.
    private func end() -> Bool {
        guard let (save, batch) = running else { return true }
        running = nil
        switch save.result() {
        case .success(let written):
            if journal.settle(batch, as: written.left, open: open?.note) { list() }
            onSaved?(written.notes, written.before)
            return true
        case .failure(let failure):
            Self.log.error("notes not written: \(String(describing: failure), privacy: .public)")
            saving = .failed
            return false
        }
    }

    private func tryAgain() {
        guard saving == .failed else { return }
        Task { await save() }
    }

    /// The window is closing: what is still unwritten is written.
    func leave() {
        close()
        resting?.cancel()
        Task { await save() }
    }

    /// At once, after a save in progress has ended.
    private func flush() {
        close()
        resting?.cancel()
        _ = end()
        guard !journal.isEmpty, let file else { return }
        let batch = journal.batch
        running = (NoteSave(batch.changes, pages: pages, to: file, drafts: drafts), batch)
        if end() { saving = .clean }
    }

    // MARK: - The book's notes

    private func list() {
        guard let document else { return lines = [] }
        lines = (0..<document.pageCount).flatMap { index -> [Line] in
            (document.page(at: index)?.annotations ?? []).filter { NoteKind.isNote($0.type ?? "") }.map { note in
                let words = (note.contents ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return Line(id: ObjectIdentifier(note), note: note, page: index + 1,
                            text: words.isEmpty ? quote(of: note) : words, colour: Color(nsColor: note.color),
                            symbol: Self.symbol(of: note.type ?? ""))
            }
        }
    }

    private static func symbol(of type: String) -> String {
        switch type {
        case "Highlight": "highlighter"
        case "Underline", "Squiggly", "StrikeOut": "underline"
        case "Text", "FreeText": "note.text"
        default: "pencil.tip"
        }
    }

    private func quote(of note: PDFAnnotation) -> String {
        guard note.type != "Text", let words = note.page?.selection(for: note.bounds)?.string else { return "" }
        let line = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > Self.quoteLength ? line.prefix(Self.quoteLength) + "…" : line
    }

    private func sign(_ note: PDFAnnotation) {
        note.userName = NSFullUserName()
        note.modificationDate = Date()
    }

    private func redraw(_ note: PDFAnnotation) {
        guard let page = note.page else { return }
        view?.annotationsChanged(on: page)
    }

    /// A rectangle of a page, as the view shows it, measured from the view's top left corner.
    private func place(_ rect: CGRect, on page: PDFPage, in view: PDFView) -> CGRect {
        let shown = view.convert(rect, from: page)
        return view.isFlipped ? shown : CGRect(x: shown.minX, y: view.bounds.height - shown.maxY, width: shown.width, height: shown.height)
    }
}
