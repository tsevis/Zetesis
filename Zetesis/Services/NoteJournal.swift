import PDFKit

/// Everything a note carries into a file. PDFKit's own copy of an annotation is left out when the file
/// is written, so a note is made anew from this.
struct NoteRecord: Sendable {
    /// The note's own name in the file (/NM); those made here always have one.
    let name: String?
    let type: String
    let bounds: CGRect
    let colour: NSColor
    let contents: String?
    let corners: [CGPoint]
    let author: String?
    let modified: Date?

    init(_ note: PDFAnnotation) {
        name = note.value(forAnnotationKey: .name) as? String
        type = note.type ?? ""
        bounds = note.bounds
        colour = note.color
        contents = note.contents
        corners = (note.quadrilateralPoints ?? []).map(\.pointValue)
        author = note.userName
        modified = note.modificationDate
    }

    func annotation() -> PDFAnnotation {
        let note = PDFAnnotation(bounds: bounds, forType: PDFAnnotationSubtype(rawValue: "/\(type)"), withProperties: nil)
        if !corners.isEmpty { note.quadrilateralPoints = corners.map { NSValue(point: $0) } }
        if let name { note.setValue(name, forAnnotationKey: .name) }
        write(on: note)
        return note
    }

    /// Puts on a note that is there already what can be changed here: its words and its colour.
    func write(on note: PDFAnnotation) {
        note.color = colour
        note.contents = contents
        note.userName = author
        note.modificationDate = modified
    }
}

/// One thing done to a book's notes, as it is done to the book's file.
struct NoteChange: Sendable {
    let page: Int
    /// The note as the file had it, to find it by.
    let was: NoteRecord
    /// The note as it is now; nil when it was taken off.
    let now: NoteRecord?

    private static let nearness: CGFloat = 0.5

    /// Does the change to `document`; the note it left there, if any. Doing it twice is doing it once.
    @discardableResult
    func apply(to document: PDFDocument) -> PDFAnnotation? {
        guard let page = document.page(at: page) else { return nil }
        let there = find(on: page)
        guard let now else {
            there.map(page.removeAnnotation)
            return nil
        }
        if let there {
            now.write(on: there)
            return there
        }
        let note = now.annotation()
        page.addAnnotation(note)
        return note
    }

    /// By its name; a note without one by its kind and place, and by its words where several share those.
    private func find(on page: PDFPage) -> PDFAnnotation? {
        if let name = was.name { return page.annotations.first { $0.value(forAnnotationKey: .name) as? String == name } }
        let near = page.annotations.filter { $0.type == was.type && Self.isNear($0.bounds, was.bounds) }
        return near.first { $0.contents == was.contents } ?? near.first
    }

    private static func isNear(_ one: CGRect, _ other: CGRect) -> Bool {
        abs(one.minX - other.minX) < nearness && abs(one.minY - other.minY) < nearness
            && abs(one.width - other.width) < nearness && abs(one.height - other.height) < nearness
    }
}

/// What was done to a book's notes and is not in its file yet. The file is never written from the
/// document on the screen, which may be older than the file: another window or Acrobat may have put notes
/// in it since, or its disk may have been away. These changes are done to the file as it stands then.
@MainActor struct NoteJournal {
    /// The changes of one save, and which edition of each entry they are.
    struct Batch {
        let changes: [NoteChange]
        fileprivate let editions: [ObjectIdentifier: UUID]
    }

    private struct Entry {
        let note: PDFAnnotation
        let page: Int
        let was: NoteRecord
        var isTakenOff = false
        /// Never the same twice, so that a save settles only the very changes it wrote.
        var edition = UUID()
    }

    private var entries: [ObjectIdentifier: Entry] = [:]

    var isEmpty: Bool { entries.isEmpty }

    var batch: Batch {
        Batch(changes: entries.values.map { NoteChange(page: $0.page, was: $0.was, now: $0.isTakenOff ? nil : NoteRecord($0.note)) },
              editions: entries.mapValues(\.edition))
    }

    /// To be told of a note that was just put on its page, and of one about to be changed.
    mutating func touch(_ note: PDFAnnotation) {
        guard let page = note.page, let document = page.document else { return }
        var entry = entries[ObjectIdentifier(note)] ?? Entry(note: note, page: document.index(for: page), was: NoteRecord(note))
        entry.edition = UUID()
        entries[ObjectIdentifier(note)] = entry
    }

    /// To be told of a note about to be taken off its page.
    mutating func takeOff(_ note: PDFAnnotation) {
        touch(note)
        entries[ObjectIdentifier(note)]?.isTakenOff = true
    }

    /// A note that never held anything was never there.
    mutating func forget(_ note: PDFAnnotation) { entries[ObjectIdentifier(note)] = nil }

    /// The batch is in the file: what was not changed again since is done with.
    mutating func settle(_ batch: Batch) {
        entries = entries.filter { batch.editions[$0.key] != $0.value.edition }
    }

    /// The same changes, done to `document`, which was opened from the file anew.
    func moved(to document: PDFDocument) -> NoteJournal {
        var next = NoteJournal()
        for entry in entries.values {
            let change = NoteChange(page: entry.page, was: entry.was, now: entry.isTakenOff ? nil : NoteRecord(entry.note))
            let note = change.apply(to: document) ?? entry.note
            next.entries[ObjectIdentifier(note)] = Entry(note: note, page: entry.page, was: entry.was, isTakenOff: entry.isTakenOff)
        }
        return next
    }
}
