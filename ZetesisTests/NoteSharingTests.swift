import AppKit
import Foundation
import PDFKit
import Testing

/// The same note, changed in two windows or by another program while its book is open here.
/// One test at a time, as in NoteSavingTests: every NoteBook hears of an app that quits.
extension NoteSavingTests {
    private func onlyNote(of desk: Desk) throws -> PDFAnnotation { try #require(desk.notes.lines.first?.note) }

    private func write(_ words: String, on note: PDFAnnotation, in desk: Desk) async {
        desk.notes.show(note)
        desk.notes.write(words)
        desk.notes.close()
        await desk.notes.save()
    }

    private func remove(_ note: PDFAnnotation, in desk: Desk) async {
        desk.notes.show(note)
        desk.notes.remove()
        await desk.notes.save()
    }

    /// What another program does to the notes of the first page.
    private func elsewhere(_ work: (PDFPage) throws -> Void) throws {
        let document = try #require(PDFDocument(url: file))
        try work(try #require(document.page(at: 0)))
        let made = folder.appending(path: "elsewhere.pdf")
        #expect(document.write(to: made))
        _ = try FileManager.default.replaceItemAt(file, withItemAt: made)
    }

    @Test("What two windows write on one note is all there, on the page too, and each can go on with its own")
    func wordsOfTwoWindows() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "at first") }
        let first = Desk(file), second = Desk(file)
        await write("from the first", on: try onlyNote(of: first), in: first)
        await write("from the second", on: try onlyNote(of: second), in: second)
        #expect(try onDisk() == ["from the first\n\nfrom the second"])
        #expect(second.notes.lines.map(\.text) == ["from the first\n\nfrom the second"])
        await write("changed by the first", on: try onlyNote(of: first), in: first)
        #expect(try onDisk() == ["changed by the first\n\nfrom the second"])
    }

    @Test("What is typed on a card while its note is being saved does not take the place of the other window's words")
    func cardOpenWhileSaving() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "at first") }
        let first = Desk(file), second = Desk(file)
        await write("from the first", on: try onlyNote(of: first), in: first)
        let note = try onlyNote(of: second)
        second.notes.show(note)
        second.notes.write("from the second")
        second.notes.close()
        let saving = await second.beginSaving()
        second.notes.show(note)
        await saving.value
        second.notes.write("from the second, longer")
        second.notes.close()
        await second.notes.save()
        #expect(try onDisk() == ["from the first\n\nfrom the second, longer"])
    }

    @Test("A note taken off here keeps the words another window wrote on it since")
    func takenOffAfterWords() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "seen by both") }
        let first = Desk(file), second = Desk(file)
        await write("seen by both\n\nseen by one", on: try onlyNote(of: first), in: first)
        await remove(try onlyNote(of: second), in: second)
        #expect(try onDisk() == ["seen by one"])
    }

    enum Outside: CaseIterable { case named, recoloured, rewritten, moved }

    private func change(_ note: PDFAnnotation, _ how: Outside) {
        note.setValue("c1a5-of-another-program", forAnnotationKey: .name)
        note.modificationDate = Date(timeIntervalSinceNow: 3600)
        switch how {
        case .named: break
        case .recoloured: note.color = NoteColour.pink.ink
        case .rewritten: note.contents = "old, and more"
        case .moved: note.bounds = note.bounds.offsetBy(dx: 60, dy: -200)
        }
    }

    @Test("An old note that another program changed while the book was open is still one note", arguments: Outside.allCases)
    func changedElsewhere(_ how: Outside) async throws {
        try put(Mark(words: "old"), Mark(words: "its neighbour"))
        let desk = Desk(file)
        try elsewhere { page in change(try #require(page.annotations.first { $0.contents == "old" }), how) }
        let note = try #require(desk.notes.lines.first { $0.text == "old" }?.note)
        desk.notes.show(note)
        desk.notes.tint(.green)
        desk.notes.close()
        await desk.notes.save()
        #expect(try onDisk() == ["its neighbour", how == .rewritten ? "old, and more" : "old"])
        #expect(try marks().filter(isGreen).count == 1)
        // By the name the other program gave it, it is found again.
        await write("new", on: note, in: desk)
        #expect(try marks().count == 2)
    }

    @Test("Of two marks alike in everything, both windows take off the same one: the other stays")
    func sameTwinTakenOffTwice() async throws {
        try put(Mark(), Mark())
        for desk in [Desk(file), Desk(file)] { await remove(desk.notes.lines[0].note, in: desk) }
        #expect(try marks().count == 1)
    }

    @Test("Of two marks alike in everything, each window takes off another one: none stays")
    func bothTwinsTakenOff() async throws {
        try put(Mark(), Mark())
        for (number, desk) in [Desk(file), Desk(file)].enumerated() { await remove(desk.notes.lines[number].note, in: desk) }
        #expect(try marks().isEmpty)
    }

    @Test("A mark made anew in another window is not taken off in the place of the old one")
    func markedAnew() async throws {
        try put(Mark())
        let first = Desk(file), second = Desk(file)
        await remove(try onlyNote(of: first), in: first)
        try elsewhere { page in
            let note = PDFAnnotation(bounds: CGRect(x: 40, y: 595, width: 120, height: 20), forType: .highlight, withProperties: nil)
            note.color = NoteColour.green.ink
            note.setValue(NoteRecord.ours + "made-by-a-window", forAnnotationKey: .name)
            page.addAnnotation(note)
        }
        await remove(try onlyNote(of: second), in: second)
        #expect(try marks().count == 1)
    }

    /// Something done while the book's disk is away, and so not written.
    private func whileAway(_ work: () async throws -> Void) async throws {
        let away = folder.appendingPathExtension("away")
        try FileManager.default.moveItem(at: folder, to: away)
        try await work()
        try FileManager.default.moveItem(at: away, to: folder)
    }

    @Test("Words written elsewhere on a note that was taken off here stay, also when the book is opened anew in between")
    func takenOffAndOpenedAnew() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "a") }
        let first = Desk(file), second = Desk(file)
        try await whileAway { await remove(try onlyNote(of: second), in: second) }
        await write("a\n\nnever seen", on: try onlyNote(of: first), in: first)
        let again = Desk(file, notes: second.notes)
        await again.notes.save()
        #expect(try onDisk() == ["never seen"])
    }

    @Test("A note taken off here goes, although another program gave it a name before the book was opened anew")
    func takenOffAndNamed() async throws {
        try put(Mark(words: "old"))
        let desk = Desk(file)
        try await whileAway { await remove(try onlyNote(of: desk), in: desk) }
        try elsewhere { $0.annotations.first { $0.contents == "old" }?.setValue("of-another-program", forAnnotationKey: .name) }
        let again = Desk(file, notes: desk.notes)
        await again.notes.save()
        #expect(try marks().isEmpty)
    }

    @Test("Of two marks alike in everything one is written on, and the other after the book is opened anew", arguments: [true, false])
    func twinsAndOpenedAnew(isRemoved: Bool) async throws {
        for _ in 1...6 {  // the order of the changes was once left to chance
            for mark in try marks() { try elsewhere { page in page.annotations.first { $0.bounds == mark.bounds }.map(page.removeAnnotation) } }
            try put(Mark(), Mark())
            let desk = Desk(file)
            desk.notes.show(desk.notes.lines[0].note)
            desk.notes.write("one")
            desk.notes.close()
            let again = Desk(file, notes: desk.notes)
            let other = try #require(again.notes.lines.first { ($0.note.contents ?? "").isEmpty }?.note)
            if isRemoved { await remove(other, in: again) } else { await write("two", on: other, in: again) }
            #expect(try onDisk() == (isRemoved ? ["one"] : ["one", "two"]))
        }
    }

    @Test("A note that another window only made shorter is taken off")
    func takenOffAfterShortening() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "a\n\nb and c") }
        let first = Desk(file), second = Desk(file)
        await write("b", on: try onlyNote(of: first), in: first)
        await remove(try onlyNote(of: second), in: second)
        #expect(try marks().isEmpty)
    }

    @Test("Two windows that write on one note in turn keep all of it, and no paragraph twice")
    func inTurn() async throws {
        try await Desk(file).saved { try $0.mark(page: 1, saying: "start") }
        let desks = [Desk(file), Desk(file)]
        for round in 1...10 {
            let note = try onlyNote(of: desks[round % 2])
            await write((note.contents ?? "") + " w\(round)", on: note, in: desks[round % 2])
        }
        let words = try #require(try onDisk().first), paragraphs = words.components(separatedBy: "\n\n")
        #expect((1...10).allSatisfy { words.split(whereSeparator: \.isWhitespace).contains("w\($0)") })
        #expect(Set(paragraphs).count == paragraphs.count)
    }

    @Test("Two marks alike in everything are taken off, of which another program had taken off one: none stays")
    func bothTwinsOneGone() async throws {
        try put(Mark(), Mark())
        let desk = Desk(file)
        try elsewhere { page in page.removeAnnotation(page.annotations[0]) }
        for note in desk.notes.lines.map(\.note) {
            desk.notes.show(note)
            desk.notes.remove()
        }
        await desk.notes.save()
        #expect(try marks().isEmpty)
    }

    @Test("What another program put in the place of an old note, or wrote again elsewhere, is not taken off with it", arguments: [true, false])
    func madeElsewhere(inPlace: Bool) async throws {
        try put(Mark(words: "to do"))
        let desk = Desk(file)
        try elsewhere { page in
            page.removeAnnotation(page.annotations[0])
            let note = PDFAnnotation(bounds: CGRect(x: 40, y: inPlace ? 595 : 100, width: 120, height: 20), forType: .highlight, withProperties: nil)
            note.contents = "to do"
            note.color = inPlace ? NoteColour.green.ink : NoteColour.yellow.ink
            page.addAnnotation(note)
        }
        await remove(try onlyNote(of: desk), in: desk)
        #expect(try marks().count == 1)
    }

    @Test("Of marks that share a name, or have an empty one, the right one is taken off", arguments: ["same", ""])
    func sharedName(_ name: String) async throws {
        try put(Mark(words: "one"), Mark(colour: .green, words: "two"))
        try elsewhere { $0.annotations.forEach { $0.setValue(name, forAnnotationKey: .name) } }
        let desk = Desk(file)
        await remove(try #require(desk.notes.lines.first { $0.text == "two" }?.note), in: desk)
        #expect(try onDisk() == ["one"])
    }

    @Test("Two versions of a note's words are put together without losing any of them", arguments: [
        ("b", "a", "a", "b"),
        ("mine", "a", "theirs", "theirs\n\nmine"),
        ("mine", nil, "theirs", "theirs\n\nmine"),
        ("See p. 12", "?", "See p. 1", "See p. 1\n\nSee p. 12"),
        ("a", "a\n\nb", "a\n\nb\n\nc", "a\n\nc"),
        ("old ", "old", "new", "new"),
        ("a\n\nc", "a", "a\n\nc", "a\n\nc"),
        ("mine", "a", "theirs\n\nmine", "theirs\n\nmine"),
        ("a2", "a", "a\n\nb", "a2\n\nb"),
        ("", "a", "a\r\rb", "b"),
        ("", "a", "theirs", "theirs"),
        ("b", "x\u{7}y", "x y", "b"),
    ] as [(String, String?, String, String)])
    func versions(mine: String, before: String?, theirs: String, both: String) {
        #expect(NoteWords.merged(mine, since: before, into: theirs) == both)
    }
}
