import CryptoKit
import PDFKit

/// Everything a note carries into a file. PDFKit's own copy of an annotation is left out when the file
/// is written, so a note is made anew from this.
struct NoteRecord: Sendable {
    /// The note's own name in the file (/NM); those made here always have one.
    private(set) var name: String?
    let type: String
    let bounds: CGRect
    let colour: NSColor
    let contents: String?
    let corners: [CGPoint]
    let author: String?
    let modified: Date?

    init(_ note: PDFAnnotation) {
        // An empty name is none: PDFKit gives it back as it is.
        name = (note.value(forAnnotationKey: .name) as? String).flatMap { $0.isEmpty ? nil : $0 }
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
        if let name, NoteRecord(note).name == nil { note.setValue(name, forAnnotationKey: .name) }
        if !colour.isEqual(before.colour) { note.color = colour }
        if contents != before.contents { note.contents = NoteWords.merged(contents, since: before.contents, into: note.contents) }
        if author != before.author { note.userName = author }
        if modified != before.modified { note.modificationDate = modified }
    }

    /// The same note, by the name it was given since.
    func named(_ name: String?) -> NoteRecord {
        var record = self
        record.name = name
        return record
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

    /// Alike in everything that can be changed here; `whenever` it was last changed, when that does not count.
    func isLike(_ other: NoteRecord, whenever: Bool = false) -> Bool {
        let isOfThen = switch (modified, other.modified) {
        case (nil, nil): true
        case (let one?, let two?): abs(one.timeIntervalSince(two)) < Self.sameMoment
        default: false
        }
        return (whenever || isOfThen) && contents ?? "" == other.contents ?? "" && author ?? "" == other.author ?? "" && hasShade(of: other)
    }

    private func hasShade(of other: NoteRecord) -> Bool {
        guard let one = colour.usingColorSpace(.sRGB), let two = other.colour.usingColorSpace(.sRGB) else { return colour.isEqual(other.colour) }
        return abs(one.redComponent - two.redComponent) < Self.sameShade && abs(one.greenComponent - two.greenComponent) < Self.sameShade
            && abs(one.blueComponent - two.blueComponent) < Self.sameShade
    }

    /// What every name given here begins with.
    static let ours = "zetesis-"

    /// The start of a name for a note that has none, made of what the file says of it: two windows on one file
    /// give it the same.
    var given: String {
        let told = [type, "\(Int(bounds.minX.rounded()))", "\(Int(bounds.minY.rounded()))", contents ?? "", author ?? "",
                    "\(Int(modified?.timeIntervalSince1970 ?? 0))", colour.usingColorSpace(.sRGB)?.description ?? ""]
        return NoteRecord.ours + SHA256.hash(data: Data(told.joined(separator: "\n").utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

/// What was done to a book's notes and is not in its file yet. The file is never written from the
/// document on the screen, which may be older than the file: another window or Acrobat may have put notes
/// in it since, or its disk may have been away. These changes are done to the file as it stands then.
@MainActor struct NoteJournal {
    /// The changes of one save, and which edition of each entry they are.
    struct Batch {
        var changes: [NoteChange] { done.map(\.change) }
        fileprivate let done: [(id: ObjectIdentifier, change: NoteChange, edition: UUID)]
    }

    private struct Entry {
        let note: PDFAnnotation
        let page: Int
        /// The page the note is on, or was before it was taken off.
        let leaf: PDFPage
        /// The note as the file has it.
        var was: NoteRecord
        /// The names of the notes that were like it in everything, its own among them, in the order of the file.
        let twins: [String]
        /// Made here, and not in the file when it was.
        var isNew = false
        var isTakenOff = false
        /// Their changes are done in the order in which they were begun.
        let order: Int
        /// Never the same twice, so that a save settles only the very changes it wrote.
        var edition = UUID()
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    /// The names meant for notes that have none and are alike in everything, all given when the first of them is
    /// changed: by then they are still in the order the file has them in. The notes are held, so that no other
    /// takes the place of one in memory.
    private var names: [ObjectIdentifier: (note: PDFAnnotation, name: String, twins: [String])] = [:]

    /// How many changes have been begun.
    private var begun = 0

    var isEmpty: Bool { entries.isEmpty }

    var batch: Batch {
        let neighbours = Dictionary(entries.values.map { ($0.page, neighbours(on: $0.leaf, page: $0.page)) }) { one, _ in one }
        return Batch(done: entries.sorted { $0.value.order < $1.value.order }.map { id, entry in
            let now = NoteRecord(entry.note), others = (neighbours[entry.page] ?? [:]).filter { $0.key != id }.map(\.value)
            return (id, NoteChange(page: entry.page, was: entry.was, now: entry.isTakenOff ? nil : now, name: now.name, twins: entry.twins,
                                   others: others), entry.edition)
        })
    }

    /// The notes of a page as the file had them, those that were taken off here too, each by the name it has now.
    private func neighbours(on leaf: PDFPage, page: Int) -> [ObjectIdentifier: NoteChange.Neighbour] {
        let untouched = leaf.annotations.filter { entries[ObjectIdentifier($0)] == nil }
            .map { (ObjectIdentifier($0), NoteChange.Neighbour(record: NoteRecord($0), isNew: false, isTakenOff: false)) }
        let touched = entries.filter { $0.value.page == page }.map { id, entry in
            (id, NoteChange.Neighbour(record: entry.was.named(NoteRecord(entry.note).name), isNew: entry.isNew,
                                          isTakenOff: entry.isTakenOff))
        }
        return Dictionary(untouched + touched) { one, _ in one }
    }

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
        let shown = NoteRecord(note)
        if shown.name == nil, names[id] == nil { nameAll(like: shown, on: page) }
        // A name that was given here may not be in the file yet: the note is found by the rest of it too.
        let given = names[id].flatMap { shown.name == nil || shown.name == $0.name ? $0 : nil }
        entries[id] = Entry(note: note, page: document.index(for: page), leaf: page, was: given == nil ? shown : shown.named(nil),
                            twins: given?.twins ?? [], order: begun)
        begun += 1
        if let given { note.setValue(given.name, forAnnotationKey: .name) }
    }

    private mutating func nameAll(like was: NoteRecord, on page: PDFPage) {
        let taken = Set(names.values.map(\.name) + (page.annotations + entries.values.map(\.note)).compactMap { $0.value(forAnnotationKey: .name) as? String })
        let alike = page.annotations.filter { note in
            let record = NoteRecord(note)
            return record.name == nil && names[ObjectIdentifier(note)] == nil && record.isBeside(was) && record.isLike(was)
        }
        let free = (1...).lazy.map { "\(was.given)-\($0)" }.filter { !taken.contains($0) }
        let twins = Array(free.prefix(alike.count))
        for (note, name) in zip(alike, twins) { names[ObjectIdentifier(note)] = (note, name, twins) }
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

    /// The batch is in the file, which has its notes as `written`: what was not changed again since is done with,
    /// and the rest is measured from what was written. A note that has more words in the file, or another name
    /// there, gets them here too, unless its card is `open`. True when one got more words.
    mutating func settle(_ batch: Batch, as written: [NoteRecord?], open: PDFAnnotation?) -> Bool {
        var gotWords = false
        for (done, record) in zip(batch.done, written) {
            guard let entry = entries[done.id] else { continue }
            let isDone = entry.edition == done.edition
            if let name = record?.name, name != NoteRecord(entry.note).name { entry.note.setValue(name, forAnnotationKey: .name) }
            if isDone, !entry.isTakenOff, entry.note !== open, let record, record.contents != entry.note.contents {
                entry.note.contents = record.contents
                gotWords = true
            }
            if isDone { entries[done.id] = nil } else if let now = done.change.now { entries[done.id]?.was = now.named(record?.name ?? now.name) }
        }
        return gotWords
    }

    /// The same changes, done to `document`, which was opened from the file anew.
    func moved(to document: PDFDocument) -> NoteJournal {
        var next = NoteJournal()
        for (id, change, _) in batch.done {
            guard let entry = entries[id] else { continue }
            // What the file says by now was not seen by whoever took the note off.
            let was = entry.isTakenOff ? entry.was : change.record(in: document) ?? entry.was
            let note = change.apply(to: document) ?? entry.note
            next.entries[ObjectIdentifier(note)] = Entry(note: note, page: entry.page, leaf: document.page(at: entry.page) ?? entry.leaf, was: was,
                                                         twins: entry.twins, isNew: entry.isNew, isTakenOff: entry.isTakenOff, order: entry.order)
        }
        next.begun = begun
        next.names = names(in: document)
        return next
    }

    /// The names given here, for the notes of `document` that were given them just now.
    private func names(in document: PDFDocument) -> [ObjectIdentifier: (note: PDFAnnotation, name: String, twins: [String])] {
        let given = Dictionary(names.values.map { ($0.name, $0.twins) }) { one, _ in one }
        let notes = Set(entries.values.map(\.page)).flatMap { document.page(at: $0)?.annotations ?? [] }
        return Dictionary(notes.compactMap { note in
            NoteRecord(note).name.flatMap { name in given[name].map { (ObjectIdentifier(note), (note, name, $0)) } }
        }) { one, _ in one }
    }
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
