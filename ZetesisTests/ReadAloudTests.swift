import Foundation
import Testing

@Suite struct SpokenPageTests {
    private func texts(_ source: String, neighbours: [String] = [], isLast: Bool = true) -> [String] {
        SpokenPage.read(source, page: 1, neighbours: neighbours, isLast: isLast).sentences.map(\.text)
    }

    @Test("A word cut at the end of a line is said whole, and lines are no pauses")
    func joinsLines() {
        #expect(texts("Η τέχνη του ψηφιδω-\nτού είναι παλιά\nόσο η πόλη.") == ["Η τέχνη του ψηφιδωτού είναι παλιά όσο η πόλη."])
    }

    @Test("Running heads and page numbers are not read, whatever side they stand on")
    func leavesFurnitureOut() {
        let page = "24 The Art of Mosaic\nThe first floors were made of pebbles.\nThen came glass."
        #expect(texts(page, neighbours: ["Another chapter\nWords here.", "The Art of Mosaic 26\nOther words."])
            == ["The first floors were made of pebbles.", "Then came glass."])
        #expect(texts("Only words stand here.\n– 25 –") == ["Only words stand here."])
    }

    @Test("A footnote's number is not said, a year and a volume are")
    func footnotes() {
        #expect(texts("The mosaic was found12 in 1922 and moved.13 See vol.12 there.") == ["The mosaic was found in 1922 and moved.", "See vol.12 there."])
    }

    @Test("Abbreviations and initials do not end a sentence; a Greek question does")
    func sentences() {
        #expect(texts("Ο κ. Παπαδόπουλος ήρθε το 1922. Τι λες; Ναι, είπε· και έφυγε.")
            == ["Ο κ. Παπαδόπουλος ήρθε το 1922.", "Τι λες;", "Ναι, είπε· και έφυγε."])
        #expect(texts("It is late (see fig. 3). E. H. Gombrich wrote it.") == ["It is late (see fig. 3).", "E. H. Gombrich wrote it."])
    }

    @Test("A heading is said apart from the words under it")
    func headings() {
        #expect(texts("Chapter One\nThe city was built on seven hills by the sea\nand its walls were as high as the towers of it.").first == "Chapter One")
    }

    @Test("A sentence that goes on overleaf is one, and is lit on both pages")
    func carries() throws {
        let first = SpokenPage.read("It began. The long sen-", page: 4)
        #expect(first.sentences.map(\.text) == ["It began."])
        let next = SpokenPage.read("tence ends here. Another.", page: 5, carried: first.carried, isLast: true)
        let whole = try #require(next.sentences.first)
        #expect(whole.text == "The long sentence ends here.")
        #expect(whole.ranges(of: whole.all) == [4: NSRange(location: 10, length: 12), 5: NSRange(location: 0, length: 16)])
        #expect(next.sentences.count == 2)
    }

    @Test("The old Greek accents are said as today's, and light the letters they stand on")
    func polytonic() throws {
        let source = "Ἡ ζωὴ τῶν ἀνθρώπων, τῷ προϊόντι."
        let said = try #require(SpokenPage.read(source, page: 1, isLast: true).sentences.first)
        #expect(said.text == "Η ζωή τών ανθρώπων, τώ προϊόντι.")
        let word = (said.text as NSString).range(of: "ανθρώπων")
        #expect(said.ranges(of: word)[1] == (source as NSString).range(of: "ἀνθρώπων"))
    }

    @Test("A page with nothing on it still says what was left from the one before")
    func emptyPage() {
        let left = SpokenPage.read("Left over", page: 1).carried
        #expect(left?.text == "Left over")
        #expect(SpokenPage.read("  \n12\n", page: 2, carried: left).sentences.map(\.text) == ["Left over"])
    }
}

@Suite struct AppVoiceTests {
    private let compact = AppVoice(id: "com.apple.voice.compact.el-GR.Melina", name: "Melina", language: "el-GR", quality: .usual)
    private let smallest = AppVoice(id: "com.apple.voice.super-compact.el-GR.Melina", name: "Melina", language: "el-GR", quality: .usual)
    private let enhanced = AppVoice(id: "com.apple.voice.enhanced.el-GR.Melina", name: "Melina (Enhanced)", language: "el-GR", quality: .enhanced)
    private let toy = AppVoice(id: "com.apple.eloquence.el-GR.Eddy", name: "Eddy", language: "el-GR", quality: .usual)

    @Test("Each voice is offered once in its better form, and toys are not offered")
    func shelf() {
        #expect(AppVoice.shelf([smallest, toy, compact]) == [compact])
        #expect(AppVoice.shelf([smallest, compact, enhanced]) == [enhanced, compact])
    }

    @Test("The chosen voice reads; one taken off the Mac gives way to the best there is")
    func pick() {
        let shelf = [enhanced, compact]
        #expect(AppVoice.pick(for: "el", from: shelf, chosen: compact.id, usual: nil) == compact)
        #expect(AppVoice.pick(for: "el", from: shelf, chosen: "gone", usual: compact.id) == enhanced)
        #expect(AppVoice.pick(for: "fr", from: shelf, chosen: nil, usual: nil) == nil)
    }

    @Test("Without a choice, a voice of the language's first country reads, unless another is better")
    func home() {
        let canada = AppVoice(id: "ca", name: "Amélie", language: "fr-CA", quality: .usual)
        let france = AppVoice(id: "fr", name: "Thomas", language: "fr-FR", quality: .usual)
        let better = AppVoice(id: "ca+", name: "Amélie (Premium)", language: "fr-CA", quality: .premium)
        #expect(AppVoice.pick(for: "fr", from: [canada, france], chosen: nil, usual: canada.id) == france)
        #expect(AppVoice.pick(for: "fr", from: [better, canada, france], chosen: nil, usual: nil) == better)
        #expect(better.bareName == "Amélie")
        #expect(canada.bareName == "Amélie")
    }

    @Test("A better voice is offered until one as good is here, and only the language waited for is told of it")
    func better() {
        #expect(BetterVoice.forLanguage("el", having: [compact]) == BetterVoice(name: "Melina", quality: .enhanced))
        #expect(BetterVoice.forLanguage("el", having: [enhanced, compact]) == nil)
        #expect(BetterVoice.arrived(from: [compact], to: [enhanced, compact], awaited: ["el", "fr"]) == ["el"])
        #expect(BetterVoice.arrived(from: [compact], to: [enhanced, compact], awaited: ["fr"]).isEmpty)
        #expect(BetterVoice.arrived(from: [enhanced], to: [enhanced, compact], awaited: ["el"]).isEmpty)
    }

    @Test("A foreign sentence is said in its own language, a short one in the page's")
    func languages() {
        #expect(SpokenLanguage.of("Η λέξη mosaic είναι ξένη.", onPageIn: "en") == "el")
        #expect(SpokenLanguage.of("La mosaïque est un art très ancien que les Grecs ont beaucoup aimé.", onPageIn: "en") == "fr")
        #expect(SpokenLanguage.of("Museo Nazionale", onPageIn: "it") == "it")
    }
}
