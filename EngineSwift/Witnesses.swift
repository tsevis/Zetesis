import Foundation

/// The topics of the library's books, as topics.json has them.
struct Topics {
    static let unsorted: ExactText = ""
    /// What earlier versions called unsorted books; still read as unsorted.
    static let legacyUnsorted: ExactText = "Άλλα"

    struct Entry {
        let json: JSONObject
        var topic: ExactText { ExactText(json["topic"]?.string ?? "") }
        var isAutomatic: Bool { json["auto"]?.bool ?? false }
        var isSorted: Bool { Topics.isTopic(topic) }
    }

    static func isTopic(_ name: ExactText) -> Bool { name != unsorted && name != legacyUnsorted }

    var json: JSONObject

    init(_ json: JSONObject) { self.json = json }

    init(home: EngineHome) throws {
        json = try home.topics.isMissing() ? JSONObject() : JSONReader.read(home.topics.contents()).object ?? JSONObject()
    }

    subscript(key: ExactText) -> Entry? { json[key]?.object.map(Entry.init) }
    var keys: [ExactText] { json.keys }
    /// The names of the topics that have a book.
    var names: [ExactText] { Set(keys.compactMap { self[$0] }.filter(\.isSorted).map(\.topic)).sorted() }

    func save(home: EngineHome) throws { try SafeWrite.write(JSONWriter.write(.object(json), indent: 1), to: home.topics) }

    func adding(_ entries: [(ExactText, JSONObject)]) -> Topics {
        var topics = self
        for (key, entry) in entries { topics.json[key] = .object(entry) }
        return topics
    }
}

/// What speaks for each topic when a book is filed, and what they say together: the topics of the books nearest to it in
/// meaning, how near each topic's name is, and the numbers that librarians gave it. The reasons for each rule and how it
/// was measured: Engine/witnesses.py and documents/topics.md.
struct Witnesses {
    typealias Shares = Ordered<ExactText, Double>

    /// The number of the rule a guess was made by: when the rule gets better, older guesses are judged again.
    static let rule: Int64 = 1
    private static let neighbours = 15, closenessPower = 12.0, guessWeight = 0.5, fewestPlaced = 3
    private static let textWeight = 1.7, nameWeight = 0.55, numberWeight = 0.5
    private static let digitPower = 3.0, nameSharpness = 25.0
    /// No witness alone can rule a topic out.
    private static let doubt = 0.02

    let topics: Topics, vectors: Ordered<ExactText, BookVector>, numbers: [ExactText: Set<ExactText>]
    private let names: [(topic: ExactText, parts: [BookVector])]
    /// The weight of each book that says what its topic is about.
    private(set) var speaking = Ordered<ExactText, Double>()
    /// The books that speak and have a class.
    private var shelved: [ExactText: [ExactText]] = [:]

    init(_ topics: Topics, _ vectors: Ordered<ExactText, BookVector>, names: [(topic: ExactText, parts: [BookVector])] = [],
         numbers: [ExactText: Set<ExactText>] = [:]) {
        (self.topics, self.vectors, self.names, self.numbers) = (topics, vectors, names, numbers)
        listen()
        for (shelf, key) in speaking.keys.flatMap({ key in (numbers[key] ?? []).map { ($0, key) } }).sorted(by: <) { shelved[shelf, default: []].append(key) }
    }

    /// A guess does not vouch for the next guess, but where a topic has too few books that a person placed.
    private mutating func listen() {
        let known = vectors.keys.compactMap { key in topics[key].flatMap { $0.isSorted ? (key: key, topic: $0.topic, isPlaced: Self.isPlaced(key, $0)) : nil } }
        let placed = known.filter(\.isPlaced).map(\.topic).tally
        for book in known where book.isPlaced || placed[book.topic, default: 0] < Self.fewestPlaced {
            speaking[book.key, default: 0] = book.isPlaced ? 1 : Self.guessWeight
        }
    }

    // MARK: Who placed a book

    private static func plain(_ name: String) -> Letters { name.letters.folded.caseFolded.stripped }

    /// A person chose the topic, or put the book in a folder of the topic's name.
    static func isPlaced(_ key: ExactText, _ entry: Topics.Entry) -> Bool {
        guard entry.isSorted else { return false }
        if !entry.isAutomatic { return true }
        let topic = plain(entry.topic.string)
        return key.string.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).dropLast()
            .contains { plain(String(decoding: $0, as: UTF8.self)) == topic }
    }

    // MARK: What they say

    /// How sure they are together of each topic for a book, and how near the nearest book is.
    func hear(_ key: ExactText) -> (sure: Shares, closeness: Double) {
        guard let vector = vectors[key] else { return (Shares(), 0) }
        let (shares, closeness) = byText(key, vector)
        return (Self.together([(Self.textWeight, shares), (Self.nameWeight, byName(vector)), (Self.numberWeight, byNumbers(key))]), closeness)
    }

    private static func shares(of votes: Shares) -> Shares {
        let total = PythonMath.sum(votes.values)
        guard total != 0 else { return Shares() }
        return votes.pairs.reduce(into: Shares()) { $0[$1.0, default: 0] = $1.1 / total }
    }

    /// The share of each topic among the books with the same classes; a narrow class, or one of few books, says more.
    private func byNumbers(_ key: ExactText) -> Shares {
        var votes = Shares()
        for shelf in (numbers[key] ?? []).sorted() {
            let beside = (shelved[shelf] ?? []).filter { $0 != key }
            for other in beside {
                votes[topics[other]?.topic ?? "", default: 0] += pow(Self.digitPower, Double(shelf.string.codePoints)) / Double(beside.count) * speaking[other, default: 0]
            }
        }
        return Self.shares(of: votes)
    }

    /// The share of each topic among the nearest books, and how near the nearest is.
    private func byText(_ key: ExactText, _ vector: BookVector) -> (Shares, Double) {
        let near = speaking.keys.filter { $0 != key }.map { (vectors[$0].map(vector.likeness) ?? 0, $0) }.sorted(by: >).prefix(Self.neighbours)
        var votes = Shares()
        for (likeness, other) in near { votes[topics[other]?.topic ?? "", default: 0] += pow(max(likeness, 0), Self.closenessPower) * speaking[other, default: 0] }
        return (Self.shares(of: votes), near.first?.0 ?? 0)
    }

    /// The share of each topic by how near its name is, or the nearest part of it.
    private func byName(_ vector: BookVector) -> Shares {
        let near = names.compactMap { name in name.parts.map(vector.likeness).max().map { (name.topic, $0) } }
        guard let best = near.map(\.1).max() else { return Shares() }
        return Self.shares(of: near.reduce(into: Shares()) { $0[$1.0, default: 0] = exp(($1.1 - best) * Self.nameSharpness) })
    }

    /// How sure they are together of each topic; the sum is 1.
    private static func together(_ heard: [(weight: Double, shares: Shares)]) -> Shares {
        let heard = heard.filter { !$0.shares.isEmpty }
        var scores = Shares()
        for topic in Set(heard.flatMap(\.shares.keys)).sorted() {
            scores[topic, default: 0] = heard.reduce(1) { $0 * pow($1.shares[topic, default: 0] + doubt, $1.weight) }
        }
        return shares(of: scores)
    }

    // MARK: Names and numbers

    /// "03ALGORITHMS" and "2. Type" are numbered for their order; "3D Printing" and "1984" are not.
    private static let order = Pattern(#"^[\s_]*(?:0\d+|\d+[._)-])[\s_.-]*(?=\D)"#)
    private static let between = Pattern(#"[,&/·+;]|\s(?:and|und|et|και|y|e|en)\s"#)

    /// Each of the things a topic's name says, and all of it: "Type, Letters & Calligraphy" is of three.
    static func parts(ofName topic: String) -> [Letters] {
        let name = order.replacing(in: topic.letters.lowered, with: "").stripped(of: " _-.,")
        return name.isEmpty ? [] : (between.split(name).map(\.stripped).filter { !$0.isEmpty } + [name]).distinct
    }

    private static let dewey = Pattern(#"(\d{3})(?:\.(\d+))?"#), congress = Pattern(#"([A-Z]{1,3})-*(\d{1,5})"#), mostDecimals = 4

    /// Every class that a book's numbers put it in, the wide and the narrow: 746.14 is in 74, 746, 746.1 and 746.14.
    static func classes(dewey numbers: [String], congress letters: [String]) -> Set<ExactText> {
        var found = Set<ExactText>()
        for number in numbers.compactMap({ dewey.match($0.letters) }) {
            let whole = number[1]!.string, decimals = (number[2] ?? []).prefix(mostDecimals).string
            found.formUnion([ExactText(String(whole.prefix(2))), ExactText(whole)])
            found.formUnion(decimals.indices.map { ExactText("\(whole).\(decimals[...$0])") })
        }
        for number in letters.compactMap({ congress.match($0.letters) }) {
            let shelf = number[1]!.string, digits = Int(number[2]!.string) ?? 0
            found.formUnion([ExactText(shelf), ExactText("\(shelf)\(digits / 10)x"), ExactText("\(shelf)\(digits)")])
        }
        return found
    }
}
