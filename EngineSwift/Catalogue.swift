import Foundation

/// The numbers librarians gave the library's books, learnt from Open Library (Engine/catalogue.py). The engine never uses
/// the internet: this says what to ask, the app asks it, if the person lets it, and brings the answers with the next call.
/// A book is asked about by the ISBNs it prints of itself, and if those are not known, by its title and author. What was
/// learnt is kept, "not found" too, so no book is asked about twice unless its title or author changes.
struct Catalogue {
    /// Books looked at in one call, and asked about in one question: the address of a question must stay short.
    private static let mostBooks = 240, booksByISBN = 20, booksByTitle = 12
    private static let mostISBNs = 3
    /// So many of the books must be done before their numbers are used: one question that is never answered must not stop it.
    private static let enough = 0.95

    private let file: JSONObject
    private var known: JSONObject

    private init(home: EngineHome) {
        file = (try? JSONReader.read(home.catalogue.contents()).object) ?? JSONObject()
        known = file["books"]?.object ?? JSONObject()
    }

    private var isReady: Bool { file["ready"]?.bool ?? false }

    /// The classes of the books, once nearly all of them have been asked about.
    static func numbersInUse(home: EngineHome) -> [ExactText: Set<ExactText>] {
        let catalogue = Catalogue(home: home)
        return catalogue.isReady ? catalogue.numbers : [:]
    }

    private var numbers: [ExactText: Set<ExactText>] {
        Dictionary(uniqueKeysWithValues: known.keys.compactMap { key in
            guard let entry = known[key]?.object else { return nil }
            let classes = Witnesses.classes(dewey: entry["dewey"]?.strings ?? [], congress: entry["congress"]?.strings ?? [])
            return classes.isEmpty ? nil : (key, classes)
        })
    }

    // MARK: A step

    /// Keeps what the answers say, and tells what to ask next. The input is the answers, or `{"answers": […], "books": [keys]}`,
    /// where no other book is asked about.
    static func step(_ input: Data, home: EngineHome) throws -> Data {
        let said = try JSONReader.read(input), call = said.object
        guard let answers = said.array ?? call?["answers"]?.array else { throw CatalogueAnswer.NotUnderstood() }
        // The app names the books that may be asked about: which are private only it knows.
        let named = call?["books"].map { Set(($0.strings ?? []).map { ExactText($0) }) }
        if call != nil, named == nil { throw CatalogueAnswer.NotUnderstood() }
        let answered = try answers.map(CatalogueAnswer.init)
        var catalogue = Catalogue(home: home)
        guard let path = try IndexFile.current(home: home) else { return told([], left: 0, learnt: 0, isReady: false) }
        let before = catalogue.numbers, db = try Database(path), books = try CatalogueBook.all(db, home: home).filter { named?.contains($0.key) ?? true }
        let keys = Set(answered.flatMap(\.keys)), about = try books.filter { keys.contains($0.key) }.map { try $0.withISBNs(db, most: mostISBNs) }
        catalogue.keep(answered, about)
        let learnt = catalogue.numbers.keys.count { before[$0] == nil }
        var questions: [JSONValue] = [], ahead: [CatalogueBook] = []
        repeat {
            ahead = books.filter { !catalogue.isDone($0) }
            let batch = try ahead.prefix(mostBooks).map { try $0.withISBNs(db, most: mostISBNs) }
            questions = catalogue.questions(batch)
            if questions.isEmpty { catalogue.leave(batch) }
        } while questions.isEmpty && !ahead.isEmpty
        // Of no book that may be asked about nothing is known, which is not that all were asked about.
        let isDone = Double(ahead.count) <= (1 - enough) * Double(books.count) && !(books.isEmpty && named != nil)
        let isReady = isDone || catalogue.isReady
        try home.supportFolder.makeFolder()
        try SafeWrite.write(JSONWriter.write(.object(JSONObject([("ready", .bool(isReady)), ("books", .object(catalogue.known))]))), to: home.catalogue)
        return told(questions, left: ahead.count, learnt: learnt, isReady: isReady)
    }

    private static func told(_ questions: [JSONValue], left: Int, learnt: Int, isReady: Bool) -> Data {
        JSONWriter.write(.object(JSONObject([("questions", .array(questions)), ("left", .number(left)), ("learnt", .number(learnt)), ("ready", .bool(isReady))])))
    }

    // MARK: What is known

    /// What is known of a book under the title it has now.
    private func tried(_ book: CatalogueBook) -> (hasNumber: Bool, way: String?) {
        guard let entry = known[book.key]?.object, entry["stamp"]?.string == book.stamp else { return (false, nil) }
        return (["dewey", "congress"].contains { !(entry[$0]?.array ?? []).isEmpty }, entry["tried"]?.string)
    }

    private func isDone(_ book: CatalogueBook) -> Bool {
        let (hasNumber, way) = tried(book)
        return hasNumber || way == "title"
    }

    private mutating func keep(_ answers: [CatalogueAnswer], _ books: [CatalogueBook]) {
        let byKey = Dictionary(uniqueKeysWithValues: books.map { ($0.key, $0) })
        for answer in answers {
            guard let docs = answer.docs else { continue }  // asked again another time
            for book in answer.keys.compactMap({ byKey[$0] }) {
                let its = docs.filter { $0.isIt(book, by: answer.by) }
                let best = its.reduce(nil as CatalogueAnswer.Entry?) { best, entry in best.map { $0.worth(book).lexicographicallyPrecedes(entry.worth(book)) ? entry : $0 } ?? entry }
                let isCrowded = answer.isCut && its.isEmpty && answer.by == "title" && answer.keys.count > 1
                known[book.key] = .object(JSONObject([("stamp", .string(book.stamp)), ("tried", .string(isCrowded ? "crowd" : answer.by)),
                                                      ("dewey", .strings(best?.dewey ?? [])), ("congress", .strings(best?.congress ?? []))]))
            }
        }
    }

    /// The books that no question can be made of are done.
    private mutating func leave(_ books: [CatalogueBook]) {
        for book in books where !isDone(book) && nextWay(book) == nil { known[book.key] = .object(JSONObject([("stamp", .string(book.stamp)), ("tried", .string("title"))])) }
    }

    // MARK: Questions

    private enum Way { case isbn, title, alone }

    /// How to ask about a book: by its ISBNs, then by its title, alone if others filled the answer; nil when it is done, or
    /// has nothing to ask with.
    private func nextWay(_ book: CatalogueBook) -> Way? {
        let (hasNumber, way) = tried(book)
        if hasNumber || way == "title" { return nil }
        if !book.isbns.isEmpty, way == nil { return .isbn }
        return book.isNameable ? (way == "crowd" ? .alone : .title) : nil
    }

    private func questions(_ books: [CatalogueBook]) -> [JSONValue] {
        let ways = Dictionary(grouping: books, by: nextWay)
        func ask(_ way: Way, _ size: Int, _ query: ([CatalogueBook]) -> String) -> [JSONValue] {
            let its = ways[way] ?? []
            return stride(from: 0, to: its.count, by: size).map { start in
                let part = Array(its[start..<min(start + size, its.count)])
                return .object(JSONObject([("by", .string(way == .isbn ? "isbn" : "title")), ("keys", .array(part.map { .text($0.key) })), ("query", .string(query(part)))]))
            }
        }
        func byTitle(_ books: [CatalogueBook]) -> String { books.map(\.question).joined(separator: " OR ") }
        return ask(.isbn, Self.booksByISBN) { "isbn:(\($0.flatMap(\.isbns).joined(separator: " OR ")))" } + ask(.title, Self.booksByTitle, byTitle) + ask(.alone, 1, byTitle)
    }
}

/// A book of the library as a catalogue may know it.
struct CatalogueBook {
    let id: Int64, key: ExactText, title: Letters, author: Letters, pages: Int64
    private(set) var isbns: [String] = []

    private static let mostWords = 7, minSurname = 3
    /// Unesco counts as a book what has at least 49 pages. Without an ISBN, anything shorter is a letter or a contract as often.
    private static let minPages: Int64 = 49
    private static let noAuthor = Set(["unknown", "various", "anonymous"].map(\.letters)), operators = Set(["and", "or", "not", "to"].map(\.letters))
    private static let word = Pattern(#"[^\W_]+"#), inBrackets = Pattern(#"\(([^()]+)\)"#), site = Pattern(#"\blib(?:rary)?\b|\d?lib\.\w+"#, ignoresCase: true)
    private static let subtitle = Pattern(#"[:(\[]|  | - "#), nextAuthor = Pattern(#"[;&]| and |, (?=\w+ \w)"#)

    /// The books of the index but the papers, which are in no such catalogue.
    static func all(_ db: Database, home: EngineHome) throws -> [CatalogueBook] {
        let papers = (try? JSONReader.read(home.papers.contents()).object)?["papers"]?.array ?? []
        let left = Set(papers.compactMap { $0.object }.filter { $0["sure"]?.bool ?? false }.compactMap { $0["book"]?.integer })
        return try db.run("SELECT id, key, title, author, pages FROM books ORDER BY id").compactMap { row in
            guard let id = row[0].integer, !left.contains(id), case .text(let key) = row[1] else { return nil }
            return CatalogueBook(id: id, key: key, title: (row[2].string ?? "").letters, author: (row[3].string ?? "").letters, pages: row[4].integer ?? 0)
        }
    }

    func withISBNs(_ db: Database, most: Int) throws -> CatalogueBook {
        var book = self
        book.isbns = Array(try ISBN.ofBooks([id], db).prefix(most))
        return book
    }

    var stamp: String { "\(title.string)|\(author.string)" }

    /// The words as they are written, for a question.
    private static func written(_ text: Letters) -> [Letters] { word.all(in: text.composed.lowered).filter { !operators.contains($0) } }
    /// The words without their accents, to compare.
    static func words(_ text: Letters) -> [Letters] { written(text.folded) }
    static func titleWords(_ title: Letters) -> [Letters] { Array(words(subtitle.split(title)[0]).prefix(mostWords)) }

    private static func name(of author: Letters) -> Letters {
        let name = site.isIn(author) ? [] : Vouching.surname(of: nextAuthor.split(author)[0])
        return name.count >= minSurname && !noAuthor.contains(name) ? name : []
    }

    /// Of its first author; where the file gives none, of the one in its name: "Title (Author)".
    var surname: Letters {
        let given = Self.name(of: author)
        return given.isEmpty ? Self.inBrackets.matches(in: title).last.map { Self.name(of: $0[1]!) } ?? [] : given
    }

    /// A library may know it by its title and author.
    var isNameable: Bool { pages >= Self.minPages && !Self.titleWords(title).isEmpty && !surname.isEmpty }

    var question: String {
        "(title:(\(Self.written(Self.subtitle.split(title)[0]).prefix(Self.mostWords).map(\.string).joined(separator: " AND "))) AND author:\(surname.string))"
    }
}

/// What the internet answered to one question. Anybody can write in the catalogue.
struct CatalogueAnswer {
    struct NotUnderstood: LocalizedError { var errorDescription: String? { "a list of answers was expected, each with its keys" } }

    struct Entry {
        let title: Letters, authors: [Letters], isbns: Set<String>, dewey: [String], congress: [String]

        func isIt(_ book: CatalogueBook, by way: String) -> Bool {
            if way == "isbn" { return !isbns.isDisjoint(with: book.isbns) }
            return Set(CatalogueBook.titleWords(book.title)).isSubset(of: CatalogueBook.words(title))
                && CatalogueBook.words(Letters(authors.joined(separator: [" "]))).contains(book.surname)
        }

        /// Of the entries that may be the book: one with a title like its own (a book prints the ISBNs of others by its
        /// author too), with numbers, and with its very title.
        func worth(_ book: CatalogueBook) -> [Int] {
            let shelves = Witnesses.classes(dewey: dewey, congress: congress).count
            let own = CatalogueBook.titleWords(book.title), its = CatalogueBook.titleWords(title)
            return [Set(own).isDisjoint(with: its) ? 0 : 1, shelves > 0 ? 1 : 0, its == own ? 1 : 0, shelves]
        }
    }

    private static let mostNumbers = 40, mostSigns = 40

    let by: String, keys: [ExactText]
    /// Nil when the answer is not one.
    let docs: [Entry]?
    /// There were more than the answer holds.
    let isCut: Bool

    init(_ json: JSONValue) throws {
        guard let question = json.object, let by = question["by"]?.string, let keys = question["keys"]?.strings, let answer = question["answer"]?.string else { throw NotUnderstood() }
        (self.by, self.keys) = (by, keys.map { ExactText($0) })
        let found = (try? JSONReader.read(Data(answer.utf8), mendingHalves: true))?.object, docs = found?["docs"]?.array
        self.docs = docs?.compactMap(\.object).map(Self.entry)
        isCut = (found?["numFound"]?.integer ?? 0) > Int64(docs?.count ?? 0)
    }

    private static func entry(_ doc: JSONObject) -> Entry {
        func texts(_ name: ExactText) -> [String] { (doc[name]?.array ?? []).compactMap(\.string) }
        func numbers(_ name: ExactText) -> [String] { Array(texts(name).filter { $0.utf8.count <= mostSigns && $0.utf8.allSatisfy { $0 < 0x80 } }.prefix(mostNumbers)) }
        return Entry(title: (doc["title"]?.string ?? "").letters, authors: texts("author_name").map(\.letters),
                     isbns: Set(texts("isbn").compactMap { ISBN.full($0.letters) }), dewey: numbers("ddc"), congress: numbers("lcc"))
    }
}
