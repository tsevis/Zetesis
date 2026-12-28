import CryptoKit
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

    /// The kinds that are whole when made anew from this record. A drawing, a stamp or a file is more than it holds.
    private static let whole: Set = ["Text", "Highlight", "Underline", "Squiggly", "StrikeOut"]

    /// The note made anew, for a page that has it no more. Of a drawing that is gone only the words are left,
    /// as a note of their own; nil when there were none.
    func annotation() -> PDFAnnotation? {
        let isWhole = Self.whole.contains(type)
        guard isWhole || !(contents ?? "").isEmpty else { return nil }
        let note = PDFAnnotation(bounds: bounds, forType: isWhole ? PDFAnnotationSubtype(rawValue: "/\(type)") : .text, withProperties: nil)
        if !corners.isEmpty { note.quadrilateralPoints = corners.map { NSValue(point: $0) } }
        if let name { note.setValue(name, forAnnotationKey: .name) }
        (note.color, note.contents, note.userName, note.modificationDate) = (colour, contents, author, modified)
        return note
    }

    /// Puts on a note that is there already what has changed since `before`, and nothing else: another window
    /// or program may have changed the rest of it.
    func write(on note: PDFAnnotation, since before: NoteRecord) {
        if let name, note.value(forAnnotationKey: .name) == nil { note.setValue(name, forAnnotationKey: .name) }
        if !colour.isEqual(before.colour) { note.color = colour }
        if contents != before.contents { note.contents = contents }
        if author != before.author { note.userName = author }
        if modified != before.modified { note.modificationDate = modified }
    }

    // MARK: - The same note in two readings of a file

    private static let nearness: CGFloat = 0.5
    private static let sameShade: CGFloat = 0.02
    /// A file keeps whole seconds.
    private static let sameMoment: TimeInterval = 1.5

    /// Of the same kind and in the same place. Its size does not count for a note stuck on the page: PDFKit
    /// gives it one of its own.
    func isBeside(_ other: NoteRecord) -> Bool {
        func near(_ one: CGFloat, _ two: CGFloat) -> Bool { abs(one - two) < Self.nearness }
        let (one, two) = (bounds, other.bounds)
        guard type == other.type, near(one.minX, two.minX) else { return false }
        if type == "Text" { return near(one.minY, two.minY) || near(one.maxY, two.maxY) }
        return near(one.minY, two.minY) && near(one.width, two.width) && near(one.height, two.height)
    }

    /// Alike in everything that can be changed here.
    func isLike(_ other: NoteRecord) -> Bool {
        let isOfThen = switch (modified, other.modified) {
        case (nil, nil): true
        case (let one?, let two?): abs(one.timeIntervalSince(two)) < Self.sameMoment
        default: false
        }
        return isOfThen && contents ?? "" == other.contents ?? "" && author ?? "" == other.author ?? "" && hasShade(of: other)
    }

    private func hasShade(of other: NoteRecord) -> Bool {
        guard let one = colour.usingColorSpace(.sRGB), let two = other.colour.usingColorSpace(.sRGB) else { return colour.isEqual(other.colour) }
        return abs(one.redComponent - two.redComponent) < Self.sameShade && abs(one.greenComponent - two.greenComponent) < Self.sameShade
            && abs(one.blueComponent - two.blueComponent) < Self.sameShade
    }

    /// The start of a name for a note that has none, made of what the file says of it: two windows on one file
    /// give it the same.
    var given: String {
        let told = [type, "\(Int(bounds.minX.rounded()))", "\(Int(bounds.minY.rounded()))", contents ?? "", author ?? "",
                    "\(Int(modified?.timeIntervalSince1970 ?? 0))", colour.usingColorSpace(.sRGB)?.description ?? ""]
        return "zetesis-" + SHA256.hash(data: Data(told.joined(separator: "\n").utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

/// One thing done to a book's notes, as it is done to the book's file.
struct NoteChange: Sendable {
    let page: Int
    /// The note as the file had it, to find it by.
    let was: NoteRecord
    /// The note as it is now; nil when it was taken off.
    let now: NoteRecord?
    /// The name it had or was given here, which the file has once a change to it was written.
    let name: String?
    /// It had its place to itself: a note without a name that is found there is this one, whatever became of it.
    let wasAlone: Bool

    /// Does the change to `document`; the note it left there, if any.
    @discardableResult
    func apply(to document: PDFDocument) -> PDFAnnotation? {
        guard let page = document.page(at: page) else { return nil }
        let there = find(on: page)
        guard let now else {
            there.map(page.removeAnnotation)
            return nil
        }
        if let there {
            now.write(on: there, since: was)
            return there
        }
        guard let note = now.annotation() else { return nil }
        page.addAnnotation(note)
        return note
    }

    /// The note as `document` has it.
    func record(in document: PDFDocument) -> NoteRecord? {
        document.page(at: page).flatMap(find).map(NoteRecord.init)
    }

    /// By its name; a note that had none also by its kind and place, among those that have none still. Of
    /// several there, only one that is just as it was will do: a guess would change or take off another note.
    private func find(on page: PDFPage) -> PDFAnnotation? {
        if let name, let named = page.annotations.first(where: { $0.value(forAnnotationKey: .name) as? String == name }) { return named }
        guard was.name == nil else { return nil }
        let near = page.annotations.filter { note in
            let record = NoteRecord(note)
            return record.name == nil && record.isBeside(was)
        }
        return near.first { NoteRecord($0).isLike(was) } ?? (wasAlone && near.count == 1 ? near.first : nil)
    }
}

/// What was done to a book's notes and is not in its file yet. The file is never written from the
/// document on the screen, which may be older than the file: another window or Acrobat may have put notes
/// in it since, or its disk may have been away. These changes are done to the file as it stands then.
@MainActor struct NoteJournal {
    /// The changes of one save, and which edition of each entry they are.
    struct Batch {
        var changes: [NoteChange] { done.values.map(\.change) }
        fileprivate let done: [ObjectIdentifier: (change: NoteChange, edition: UUID)]
    }

    private struct Entry {
        let note: PDFAnnotation
        let page: Int
        /// The note as the file has it.
        var was: NoteRecord
        let wasAlone: Bool
        /// Made here, and not in the file when it was.
        var isNew = false
        var isTakenOff = false
        /// Never the same twice, so that a save settles only the very changes it wrote.
        var edition = UUID()

        @MainActor var change: NoteChange {
            let now = NoteRecord(note)
            return NoteChange(page: page, was: was, now: isTakenOff ? nil : now, name: now.name, wasAlone: wasAlone)
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    /// The names meant for notes that have none and are alike in everything, all given when the first of them is
    /// changed: by then they are still in the order the file has them in. The notes are held, so that no other
    /// takes the place of one in memory.
    private var names: [ObjectIdentifier: (note: PDFAnnotation, name: String)] = [:]

    var isEmpty: Bool { entries.isEmpty }

    var batch: Batch { Batch(done: entries.mapValues { ($0.change, $0.edition) }) }

    /// To be told of a note that was just made and put on its page.
    mutating func add(_ note: PDFAnnotation) {
        touch(note)
        entries[ObjectIdentifier(note)]?.isNew = true
    }

    /// To be told of a note about to be changed.
    mutating func touch(_ note: PDFAnnotation) {
        let id = ObjectIdentifier(note)
        if entries[id] != nil {
            entries[id]?.edition = UUID()
            return
        }
        guard let page = note.page, let document = page.document else { return }
        let was = NoteRecord(note), number = document.index(for: page)
        let goneBeside = entries.values.contains { $0.isTakenOff && $0.page == number && $0.was.isBeside(was) }
        let isAlone = !goneBeside && !page.annotations.contains { $0 !== note && NoteRecord($0).isBeside(was) }
        entries[id] = Entry(note: note, page: number, was: was, wasAlone: isAlone)
        guard was.name == nil else { return }
        if names[id] == nil { nameAll(like: was, on: page) }
        if let name = names[id]?.name { note.setValue(name, forAnnotationKey: .name) }
    }

    private mutating func nameAll(like was: NoteRecord, on page: PDFPage) {
        var taken = Set(names.values.map(\.name))
        taken.formUnion((page.annotations + entries.values.map(\.note)).compactMap { $0.value(forAnnotationKey: .name) as? String })
        var number = 1
        for note in page.annotations {
            let record = NoteRecord(note)
            guard record.name == nil, names[ObjectIdentifier(note)] == nil, record.isBeside(was), record.isLike(was) else { continue }
            while taken.contains("\(was.given)-\(number)") { number += 1 }
            taken.insert("\(was.given)-\(number)")
            names[ObjectIdentifier(note)] = (note, "\(was.given)-\(number)")
        }
    }

    /// Whether `note` is empty because its words, in the file or not yet, were taken out of it here.
    func wasEmptied(_ note: PDFAnnotation) -> Bool {
        entries[ObjectIdentifier(note)].map { ($0.isNew || !($0.was.contents ?? "").isBlank) && (note.contents ?? "").isBlank } ?? false
    }

    /// To be told of a note about to be taken off its page.
    mutating func takeOff(_ note: PDFAnnotation) {
        touch(note)
        entries[ObjectIdentifier(note)]?.isTakenOff = true
    }

    /// A note that never held anything was never there.
    mutating func forget(_ note: PDFAnnotation) { entries[ObjectIdentifier(note)] = nil }

    /// The batch is in the file: what was not changed again since is done with, and the rest is measured from
    /// what the file has now.
    mutating func settle(_ batch: Batch) {
        for (id, done) in batch.done {
            guard let entry = entries[id] else { continue }
            if entry.edition == done.edition { entries[id] = nil } else if let written = done.change.now { entries[id]?.was = written }
        }
    }

    /// The same changes, done to `document`, which was opened from the file anew.
    func moved(to document: PDFDocument) -> NoteJournal {
        var next = NoteJournal()
        for entry in entries.values {
            let change = entry.change
            let was = change.record(in: document) ?? entry.was
            let note = change.apply(to: document) ?? entry.note
            next.entries[ObjectIdentifier(note)] = Entry(note: note, page: entry.page, was: was, wasAlone: entry.wasAlone,
                                                         isNew: entry.isNew, isTakenOff: entry.isTakenOff)
        }
        return next
    }
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
