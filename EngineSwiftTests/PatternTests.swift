import XCTest

/// The patterns of the Python engine are used letter for letter, by a reader of patterns of our own.
final class PatternTests: XCTestCase {
    private var engines: TwoEngines!

    override func setUpWithError() throws { engines = try TwoEngines() }
    override func tearDown() { engines.remove() }

    private static let patterns = [
        #"\w+"#, #"[^\W\d_]+"#, #"\s+"#, #"\S+\b"#, #"\bno\b\.?\s*(\w+)"#, #"(?i)\bstraße|ſ|İ|κόσμος"#, #"(?im)^[^\w\n]*(?:references|βιβλιογραφία)[^\w\n]*$"#,
        #"(?m)^(\w)(?=.*\n)|$"#, #"a{2,3}?b"#, #"(?:ab|a)(c|bcd)?"#, #"(?<=[.)\]] )([A-Z]\w+): ([^:]{2,9}?)\.()"#, #"(?<!\bMr)(?<!\bSt)\. "#,
        #"((?:(?i:van|de) )?[A-Z][\w'’\-]+), ((?:[^\W\d_]\.[ \-]?)+)(?=,|;| and |$)"#, #"(?P<year>(?:1[5-9]\d\d|20[0-2]\d))[a-z]?\)?[.,:]?"#,
        #"\d{3,4}\s?[-–—]\s?\d{3,4}"#, #"[^\x00-\x7f]*[©®\ufffd][^\x00-\x7f]*(?=\w)"#, #"(?:[^\w\s.,;&'’\-]|[\d_½²])+"#, #"x*"#, #"(a)|(b)|"#,
    ]
    private static let texts = [
        "", "a", "aaab aab ab abcd", "References\n[1] van Gogh, V. W., and de Lang, J. Mr. Smith. St. Ives. End", "  Βιβλιογραφία \n\nΚόσμος κόσμοσ ΚΟΣΜΟΣ",
        "STRASSE Straße ſtraſse ı İ i", "x٣²½_9 No. 12 no.vii", "medi©Œval 1983a) 2031 1599, 573–580", "e\u{301} é \u{85}\u{1C}\u{2028} nb\u{A0}sp", "one. Basel: Karger. Two) Bern: Lang.",
    ]

    func testAPatternFindsWhatPythonFinds() throws {
        let code = """
            import json, re, sys
            patterns, texts = json.load(sys.stdin)
            print(json.dumps([[[[list(m.span(g)) for g in range(m.re.groups + 1)] for m in re.finditer(p, t)] for t in texts] for p in patterns]), end='')
            """
        let input = String(decoding: JSONWriter.write(.array([.strings(Self.patterns), .strings(Self.texts)])), as: UTF8.self)
        let theirs = try XCTUnwrap(JSONReader.read(Data(engines.python(["-c", code], input: input).utf8)).array)
        for (source, found) in zip(Self.patterns, theirs) {
            let pattern = Pattern(source)
            for (text, expected) in zip(Self.texts, found.array ?? []) {
                let ours = pattern.matches(in: text.letters).map { match in
                    JSONValue.array((0..<(expected.array?.first?.array?.count ?? 1)).map { group in
                        let place = match.place(group)
                        return .array([.number(place?.lowerBound ?? -1), .number(place?.upperBound ?? -1)])
                    })
                }
                XCTAssertEqual(JSONValue.array(ours), expected, "\(source) in \(text)")
            }
        }
    }

    func testLettersChangeTheirCaseAndLoseTheirAccentsAsInPython() throws {
        let texts = ["ΟΔΟΣ ΣΑΣ Σ", "İstanbul ıI", "straße ﬁn", "O'NEILL-smith's 3D x²y", "Ǆ ǅ ǆ", "Ά̈λφα ᾳ", "ŉ ǰ", "éÉ e\u{301}"]
        let code = """
            import json, sys
            from textfold import fold
            print(json.dumps([[t.lower(), t.casefold(), t.title(), t.capitalize(), fold(t), str(t.isupper()), str(t.islower())] for t in json.load(sys.stdin)]), end='')
            """
        let theirs = try JSONReader.read(Data(engines.python(["-c", code], input: String(decoding: JSONWriter.write(.strings(texts)), as: UTF8.self)).utf8))
        let ours = texts.map(\.letters).map { text in
            JSONValue.strings([text.lowered, text.caseFolded, text.titled, text.capitalized, text.folded].map(\.string) + [text.isUpper, text.isLower].map { $0 ? "True" : "False" })
        }
        XCTAssertEqual(JSONValue.array(ours), theirs)
    }
}
