import CryptoKit

/// The text read from a book, and the note beside it of the files it was read from (Engine/extract.py).
struct TextCache {
    /// A file, as the inventory names it, at the size its text was read at.
    struct Source: Equatable {
        let path: ExactText, size: Int64
    }

    private static let nameLength = 16
    private let name: String, home: EngineHome

    init(key: ExactText, home: EngineHome) {
        name = String(Insecure.SHA1.hex(of: key.string).prefix(Self.nameLength))
        self.home = home
    }

    var text: PosixPath { home.textFolder / "\(name).jsonl" }
    private var signature: PosixPath { home.textFolder / "\(name).sig" }

    /// The files the text was read from; nil when the reading was cut short, or the note cannot be read.
    func readFrom() -> [Source]? {
        guard let data = try? signature.contents(), let list = try? JSONReader.read(data).array else { return nil }
        let sources = list.compactMap { item -> Source? in
            guard let pair = item.array, pair.count == 2, let path = pair[0].string, let size = pair[1].integer else { return nil }
            return Source(path: ExactText(path), size: size)
        }
        return sources.count == list.count ? sources : nil
    }

    func record(_ sources: [Source]) throws {
        let list = sources.map { JSONValue.array([.text($0.path), .integer(String($0.size))]) }
        try SafeWrite.write(JSONWriter.write(.array(list)), to: signature)
    }

    /// The book's files as they are now, as far as they are there and the library's: a link listed earlier may lead
    /// elsewhere now.
    static func sources(of files: [String], in places: LibraryPlaces) -> [Source] {
        files.compactMap { file in
            let place = places.place(file)
            guard places.holds(place), let size = place.size, let path = places.relative(place) else { return nil }
            return Source(path: ExactText(path), size: size)
        }
    }
}
