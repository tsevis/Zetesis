import PDFKit

/// One thing done to a book's notes, as it is done to the book's file.
struct NoteChange: Sendable {
    /// Another note of the page, as the file had it when the book was opened here.
    struct Neighbour: Sendable {
        /// By the name it was given here since, if it was.
        let record: NoteRecord
        /// Made here: the file may not have it yet.
        let isNew: Bool
        /// Taken off here too.
        let isTakenOff: Bool
    }

    let page: Int
    /// The note as the file had it, to find it by.
    let was: NoteRecord
    /// The note as it is now; nil when it was taken off.
    let now: NoteRecord?
    /// The name it had or was given here, which the file has once a change to it was written.
    let name: String?
    /// The names of the notes that were like it in everything, its own among them, in the order of the file.
    let twins: [String]
    /// The other notes of the page: what they account for in the file is not this one.
    let others: [Neighbour]

    /// Does the change to `document`; the note it left there, if any.
    @discardableResult
    func apply(to document: PDFDocument) -> PDFAnnotation? {
        guard let page = document.page(at: page) else { return nil }
        nameTwins(on: page)
        let there = find(on: page)
        guard let now else {
            there.map { takeOff($0, from: page) }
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

    /// Words that were put on it elsewhere, and never seen here, stay, and the note with them.
    private func takeOff(_ note: PDFAnnotation, from page: PDFPage) {
        if let unseen = NoteWords.unseen(in: note.contents, since: was.contents) {
            note.contents = unseen
            if let name, NoteRecord(note).name == nil { note.setValue(name, forAnnotationKey: .name) }
        } else {
            page.removeAnnotation(note)
        }
    }

    // MARK: - Which one it is

    private typealias Found = (note: PDFAnnotation, record: NoteRecord)

    /// Those that are like this one in everything get their names with the first change to one of them: afterwards
    /// nothing else tells another window which of them is left.
    private func nameTwins(on page: PDFPage) {
        guard twins.count > 1 else { return }
        let alike = alike(among: notes(of: page))
        guard alike.count == twins.count else { return }
        for (one, name) in zip(alike, twins) { one.note.setValue(name, forAnnotationKey: .name) }
    }

    private func notes(of page: PDFPage) -> [Found] {
        page.annotations.map { ($0, NoteRecord($0)) }.filter { $0.record.type == was.type }
    }

    private func alike(among notes: [Found]) -> [Found] {
        notes.filter { $0.record.name == nil && $0.record.isBeside(was) && $0.record.isLike(was) }
    }

    /// By its name. A note that had none may have been given one, or changed, by another program: then it is the
    /// one that is left when all the others of the page are accounted for. Nil when that does not tell: a guess
    /// would change another note. None is taken off that could be another program's own, made in its place.
    private func find(on page: PDFPage) -> PDFAnnotation? {
        let notes = notes(of: page)
        if let name, let named = nearest(notes.filter { $0.record.name == name }) { return named.note }
        guard was.name == nil else { return nil }
        if let place = name.flatMap(twins.firstIndex), case let alike = alike(among: notes), alike.count == twins.count { return alike[place].note }
        let (free, missing) = unaccounted(in: notes)
        if let same = free.first(where: { $0.record.isBeside(was) && $0.record.isLike(was) }) { return same.note }
        if now == nil { return only(free, missing) { $0.isBeside(was) && $0.isLike(was, whenever: true) } }
        return only(free, missing) { $0.isBeside(was) } ?? only(free, missing, isIt: hasWords)
    }

    /// Names are not always one note's alone: some programs give the same to several.
    private func nearest(_ named: [Found]) -> Found? {
        let beside = named.filter { $0.record.isBeside(was) }
        return beside.first { $0.record.isLike(was) } ?? beside.first ?? named.first
    }

    /// The one note of `free` that `isIt` holds for, when it holds for no other that is missing.
    private func only(_ free: [Found], _ missing: [NoteRecord], isIt: (NoteRecord) -> Bool) -> PDFAnnotation? {
        let found = free.filter { isIt($0.record) }
        return found.count == 1 && !missing.contains(where: isIt) ? found[0].note : nil
    }

    private func hasWords(of record: NoteRecord) -> Bool {
        let words = (was.contents ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !words.isEmpty && words == (record.contents ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The notes of the file that are none of `others`, and those of `others` that are not in the file as they were.
    private func unaccounted(in notes: [Found]) -> (free: [Found], missing: [NoteRecord]) {
        let known = Set(others.compactMap(\.record.name))
        // A name given by Zetesis is found as such, or is another note's.
        var free = notes.filter { note in note.record.name.map { !known.contains($0) && !$0.hasPrefix(NoteRecord.ours) } ?? true }
        let names = notes.compactMap(\.record.name)
        var missing: [NoteRecord] = []
        for other in others where !other.isNew && other.record.type == was.type {
            // Of two that are alike and both go, whichever is left goes.
            if now == nil, other.isTakenOff, other.record.isBeside(was), other.record.isLike(was) { continue }
            if let name = other.record.name, names.contains(name) { continue }
            if let place = free.firstIndex(where: { $0.record.name == nil && $0.record.isBeside(other.record) && $0.record.isLike(other.record) }) {
                free.remove(at: place)
            } else if !names.contains(where: { $0.hasPrefix(other.record.given + "-") }) {
                missing.append(other.record)
            }
        }
        return (free, missing)
    }
}
