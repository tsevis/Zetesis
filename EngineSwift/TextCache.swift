import CryptoKit
import Foundation

/// The text read from a book, and the note beside it of the files it was read from (Engine/extract.py).
struct TextCache {
    /// A file, as the inventory names it, at the size its text was read at.
    struct Source: Equatable {
        let path: ExactText, size: Int64
    }

    /// A reading that failed for a reason that may pass: its errors, how many there were, and of which files.
    struct Attempt {
        let errors: [String], count: Int64, of: [Source]
        init(errors: [String], count: Int64, of: [Source]) { (self.errors, self.count, self.of) = (errors, count, of) }
    }

    static let endings: Set<String> = [".jsonl", ".sig", ".ocr"]
    private static let nameLength = 16
    let name: String
    private let home: EngineHome

    init(key: ExactText, home: EngineHome) {
        name = String(Insecure.SHA1.hex(of: key.string).prefix(Self.nameLength))
        self.home = home
    }

    var text: PosixPath { home.textFolder / "\(name).jsonl" }
    private var signature: PosixPath { home.textFolder / "\(name).sig" }

    /// The files the text was read from; nil when the reading was cut short, or the note cannot be read.
    func readFrom() -> [Source]? {
        guard let data = try? signature.contents() else { return nil }
        return Self.sources(try? JSONReader.read(data))
    }

    private static func sources(_ json: JSONValue?) -> [Source]? {
        guard let list = json?.array else { return nil }
        let sources = list.compactMap { item -> Source? in
            guard let pair = item.array, pair.count == 2, let path = pair[0].string, let size = pair[1].integer else { return nil }
            return Source(path: ExactText(path), size: size)
        }
        return sources.count == list.count ? sources : nil
    }

    /// The text was read from these files as they are now. One from before there were notes is trusted once.
    func isFresh(_ now: [Source]) throws -> Bool {
        guard text.exists else { return false }
        if try signature.isMissing() {
            try record(now)
            return true
        }
        return readFrom() == now
    }

    func lastAttempt() -> Attempt? {
        guard let data = try? signature.contents(), let note = try? JSONReader.read(data).object, let of = Self.sources(note["of"]) else { return nil }
        return Attempt(errors: note["retry"]?.strings ?? [], count: note["attempts"]?.integer ?? 1, of: of)
    }

    /// Before the first text of a book: if the update ends before its note is written, this one makes it be read again.
    func distrust() throws {
        if try signature.isMissing() { try record(Attempt(errors: [], count: 0, of: [])) }
    }

    /// Makes the book be read again, by this update or, should it end before, by the next.
    func forget() throws {
        if text.exists { try record(Attempt(errors: [], count: 0, of: [])) }
    }

    func record(_ sources: [Source]) throws { try SafeWrite.write(JSONWriter.write(Self.json(sources)), to: signature) }

    func record(_ attempt: Attempt) throws {
        let note = JSONObject([("retry", .strings(attempt.errors)), ("attempts", .number(attempt.count)), ("of", Self.json(attempt.of))])
        try SafeWrite.write(JSONWriter.write(.object(note)), to: signature)
    }

    private static func json(_ sources: [Source]) -> JSONValue {
        .array(sources.map { .array([.text($0.path), .number($0.size)]) })
    }

    // MARK: The pages

    /// What the index remembers the text by.
    var stamp: String {
        guard let size = text.size, let modified = text.modified else { return "none" }
        return "\(size):\(modified)"
    }

    /// The pages as they were written; none when they cannot be read.
    func rows() -> [JSONValue] { (try? readRows()) ?? [] }

    func readRows(atMost most: Int = .max) throws -> [JSONValue] {
        try text.contents().split(separator: UInt8(ascii: "\n")).prefix(most).map { try JSONReader.read(Data($0)) }
    }

    func write(_ rows: [JSONValue]) throws {
        try SafeWrite.write(rows.reduce(into: Data()) { $0 += JSONWriter.write($1) + "\n".utf8 }, to: text)
    }

    private var recognition: PosixPath { home.textFolder / "\(name).ocr" }

    /// What recognition made of the book; empty when it was not looked at yet, or the note cannot be read.
    func recognitionNote() -> JSONObject { (try? JSONReader.read(recognition.contents()).object) ?? JSONObject() }

    func isRecognised() -> Bool { recognitionNote()["state"]?.string == "done" }

    func write(_ state: Recognition) throws { try write(note: state.note) }

    func write(note: JSONObject) throws { try SafeWrite.write(JSONWriter.write(.object(note)), to: recognition) }

    /// The book's files as they are now, as far as they are there and the library's: a link listed earlier may lead
    /// elsewhere now. A file we may not read is left out, so that the book is read again when we may.
    static func sources(of files: [String], in places: LibraryPlaces) -> [Source] {
        files.compactMap { file in
            let place = places.place(file)
            guard places.holds(place), place.isReadable, let size = place.size, let path = places.relative(place) else { return nil }
            return Source(path: ExactText(path), size: size)
        }
    }
}
