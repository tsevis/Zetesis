import Foundation
import zlib

/// Books joined into groups; `of` names the group a book is in, by the first of its books.
struct BookGroups {
    private var parents: [Int64: Int64] = [:]

    func of(_ book: Int64) -> Int64 {
        var book = book
        while let parent = parents[book], parent != book { book = parent }
        return book
    }

    mutating func join(_ a: Int64, _ b: Int64) {
        let (a, b) = (of(a), of(b))
        if a != b { parents[max(a, b)] = min(a, b) }
    }
}

/// The copies, editions and parts of one another among the library's books (find in Engine/duplicates.py).
struct Duplicates {
    /// The same "file"; a "copy" of one edition; "text" that is much the same, in what may be one edition or two; another
    /// "edition"; and a book "contained" in another. In the order they are shown.
    enum Kind: String { case file, copy, text, edition, contained }

    typealias Group = (kind: Kind, books: [Int64])

    private static let sameText = 0.6, sameWork = 0.3, contained = 0.4, minContained = 20, sameLength = 0.8
    private static let titleLike = 0.7, titleBegins = 3
    /// Files of one work held against one another; of more, as of a series under one title, a person decides.
    private static let mostCompared = 12
    private static let probe: Int64 = 1 << 20
    private static let number = Pattern(#"(?i)\b(?:vol(?:ume)?|part|book|tome?|band|teil|no|issue|τόμος|том|книга)\b\.?\s*(\w+)"#)

    private(set) var found: [Group] = [], groups = BookGroups()
    private let judge: (Int64, Int64) throws -> Editions.Verdict

    init(_ books: [ShelfBook], _ sketches: [(book: Int64, sketch: [UInt32])], home: EngineHome, judge: @escaping (Int64, Int64) throws -> Editions.Verdict) throws {
        self.judge = judge
        let byID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) }), sameFile = Self.identicalFiles(books, home)
        var alike: [BookSketch.Pair] = [], inside: [BookSketch.Pair] = []
        for (pair, share, count) in BookSketch.shared(sketches) {
            guard let a = byID[pair.a], let b = byID[pair.b] else { continue }
            switch Self.kind(a, b, share: share, count: count) {
            case .contained: if try judge(pair.a, pair.b) != .copy { inside.append(pair) } else { alike.append(pair) }
            case nil: break
            default: alike.append(pair)
            }
        }
        for pair in sameFile + alike { groups.join(pair.a, pair.b) }
        try sortOut(sameFile, alike)
        var holding = Ordered<BookSketch.Pair, [Int64]>()
        for pair in inside where groups.of(pair.a) != groups.of(pair.b) {
            let (small, large) = byID[pair.b]!.pages < byID[pair.a]!.pages ? (pair.b, pair.a) : (pair.a, pair.b)
            let of = BookSketch.Pair(a: groups.of(small), b: groups.of(large))
            if holding[of] == nil { holding[of, default: []] = [small, large] }
        }
        found += holding.values.map { (.contained, $0) }
        let order: [Kind] = [.file, .copy, .text, .edition, .contained]
        let ranks = found.enumerated().map { n, group in
            (place: order.firstIndex(of: group.kind)!, size: -group.books.count, title: TitleWords.folded(byID[group.books[0]]!.title), n: n)
        }
        found = ranks.sorted { ($0.place, $0.size, $0.title, $0.n) < ($1.place, $1.size, $1.title, $1.n) }.map { found[$0.n] }
    }

    /// The books in both groups as works, each with what its files are to one another.
    private mutating func sortOut(_ sameFile: [BookSketch.Pair], _ alike: [BookSketch.Pair]) throws {
        var files = BookGroups(), sets = Ordered<Int64, [Int64]>(), works = Ordered<Int64, [[Int64]]>()
        for pair in sameFile { files.join(pair.a, pair.b) }
        for book in Set((sameFile + alike).flatMap { [$0.a, $0.b] }).sorted() { sets[files.of(book), default: []].append(book) }
        for same in sets.values { works[groups.of(same[0]), default: []].append(same) }
        for work in works.values { found += try sortedOut(work) }
    }

    // MARK: Titles

    static func numbers(_ title: Letters) -> Set<Letters> { Set(number.matches(in: title).map { TitleWords.folded($0[1]!) }) }

    /// They begin alike, one holds the other's words, and they are not different volumes of one work.
    private static func isSameTitle(_ a: Letters, _ b: Letters) -> Bool {
        let x = TitleWords.of(a), y = TitleWords.of(b), begin = min(x.count, y.count, titleBegins)
        guard begin > 0, x.prefix(begin) == y.prefix(begin), numbers(a) == numbers(b) else { return false }
        let one = Set(x), other = Set(y)
        return Double(one.intersection(other).count) >= titleLike * Double(min(one.count, other.count))
    }

    /// Two files of one work ("text" here), in whatever edition, or one contained in the other.
    private static func kind(_ a: ShelfBook, _ b: ShelfBook, share: Double, count: Int) -> Kind? {
        let (shorter, longer) = (Double(min(a.pages, b.pages)), Double(max(a.pages, b.pages)))
        if share >= sameText && shorter >= sameLength * longer || share >= sameWork && isSameTitle(a.title, b.title) { return .text }
        return share >= contained && count >= minContained ? .contained : nil
    }

    // MARK: Files

    /// Pairs of books whose files have the same size and the same bytes at the start, middle and end.
    private static func identicalFiles(_ books: [ShelfBook], _ home: EngineHome) -> [BookSketch.Pair] {
        var bySize: [Int64: [(book: Int64, path: PosixPath)]] = [:]
        for book in books {
            for file in book.files {
                let path = home.folders.place(file)
                // Reading a file that is only in iCloud would fetch it.
                if let size = path.sizeHere, size > 0 { bySize[size, default: []].append((book.id, path)) }
            }
        }
        var pairs = Set<BookSketch.Pair>()
        for (size, files) in bySize where Set(files.map(\.book)).count > 1 {
            var byContent: [[UInt]: Set<Int64>] = [:]
            for file in files { if let content = try? probe(file.path, size) { byContent[content, default: []].insert(file.book) } }
            for same in byContent.values.map({ $0.sorted() }) { for other in same.dropFirst() { pairs.insert(BookSketch.Pair(a: same[0], b: other)) } }
        }
        return pairs.sorted { ($0.a, $0.b) < ($1.a, $1.b) }
    }

    private static func probe(_ path: PosixPath, _ size: Int64) throws -> [UInt] {
        let file = open(path.text, O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { throw FileError(path) }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        return try [0, size / 2, max(0, size - probe)].map { place in
            try handle.seek(toOffset: UInt64(place))
            let data = try handle.read(upToCount: Int(probe)) ?? Data()
            return data.withUnsafeBytes { UInt(crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count))) }
        }
    }

    // MARK: One work

    /// What the files of one work are to one another; `files` are lists of books with the same file. Copies of one edition
    /// stand together, each a copy of every other. Two such sets that may be one edition or two are a group for the person
    /// to look at, and the whole work is a group of editions where it has several.
    private func sortedOut(_ files: [[Int64]]) throws -> [Group] {
        if files.count > Self.mostCompared {
            return files.filter { $0.count > 1 }.map { (.file, $0.sorted()) } + [(.text, files.joined().sorted())]
        }
        var sets: [[[Int64]]] = []
        for same in files {
            let home = try sets.firstIndex { set in try set.allSatisfy { try judge(same[0], $0[0]) == .copy } }
            if let home { sets[home].append(same) } else { sets.append([same]) }
        }
        let found: [Group] = sets.map { ($0.count > 1 ? .copy : .file, $0.joined().sorted()) }
        var editions: [(Int, Int)] = [], doubtful: [(Int, Int)] = []
        for a in sets.indices {
            for b in sets.indices.dropFirst(a + 1) {
                var isEdition = false
                for x in sets[a] { for y in sets[b] where try judge(x[0], y[0]) == .edition { isEdition = true } }
                if isEdition { editions.append((a, b)) } else { doubtful.append((a, b)) }
            }
        }
        var groups = found.filter { $0.books.count > 1 }
        for near in Self.joined(doubtful, without: editions) { groups.append((.text, near.flatMap { found[$0].books }.sorted())) }
        if !editions.isEmpty { groups.append((.edition, found.flatMap(\.books).sorted())) }
        return groups
    }

    /// The near pairs joined into groups, none of which holds a pair that is apart: a file that may be either of two
    /// editions does not make them one.
    private static func joined(_ near: [(Int, Int)], without apart: [(Int, Int)]) -> [Set<Int>] {
        var groups: [Set<Int>] = []
        for (a, b) in near where !groups.contains(where: { $0.contains(a) && $0.contains(b) }) {
            let home = groups.firstIndex { group in
                let both = group.union([a, b])
                return (group.contains(a) || group.contains(b)) && !apart.contains { both.contains($0.0) && both.contains($0.1) }
            }
            if let home { groups[home].formUnion([a, b]) } else { groups.append([a, b]) }
        }
        return groups
    }
}

private extension PosixPath {
    /// The size of a file whose content is on this disk.
    var sizeHere: Int64? {
        var found = stat()
        guard stat(text, &found) == 0, found.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        return found.st_size
    }
}
