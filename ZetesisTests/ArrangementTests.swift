import Testing

struct BookLanguageTests {
    private let greek = "Η αρχιτεκτονική των αρχαίων ναών ακολουθεί κανόνες που περιγράφουν οι συγγραφείς της εποχής, και οι τεχνίτες τους τηρούσαν με μεγάλη ακρίβεια σε κάθε έργο."
    private let english = "The ornament of the ancient temples follows rules that the writers of the time describe, and the craftsmen kept to them with great care in every work."
    private let italian = "L'ornamento dei templi antichi segue regole che gli scrittori del tempo descrivono, e gli artigiani le rispettavano con grande cura in ogni opera."

    private func language(_ title: String, _ pages: [String]) -> String {
        BookLanguage.of(title: title) { Array(pages.prefix($0)) }
    }

    /// Catches a book filed under the language of its foreign quotations or its bibliography.
    @Test func mostPagesDecide() {
        #expect(language("Vol. 3", [english, greek, greek, english, greek, greek]) == "el")
        #expect(language("Vol. 3", [italian, italian, italian, english]) == "it")
    }

    /// Catches a book of pictures filed under the language its one badly read page happens to look like.
    @Test func oneStrayPageIsNotEnough() {
        #expect(language("Vol. 3", [italian] + Array(repeating: "12", count: 11)) == "")
        #expect(language("Vol. 3", []) == "")
    }

    /// Catches an article of one page left without a language, and a title that is not heard where the pages say little.
    @Test func littleTextIsEnoughWhereThereIsNoMore() {
        #expect(language("Vol. 3", [italian]) == "it")
        #expect(language("The History of Ornament in the Ancient World", [english] + Array(repeating: "12", count: 11)) == "en")
    }

    /// Catches a picture book whose first pages have no words, given up before its text is reached.
    @Test func moreIsReadWhereTheFirstPagesSayLittle() {
        let more = BookLanguage.of(title: "Vol. 3") { $0 > 12 ? Array(repeating: italian, count: 5) : ["12", "13"] + Array(repeating: "", count: 10) }
        #expect(more == "it")
    }
}

struct ChosenLanguagesTests {
    /// Catches a book that goes back to the wrong language when it is read anew, and one that cannot be set down as unknown.
    @Test func thePersonsWordGoesFirst() {
        let chosen = ChosenLanguages().changed(["urdu": "ur", "pictures": ""])
        #expect(chosen.code(of: "urdu", recognised: "ar") == "ur")
        #expect(chosen.code(of: "pictures", recognised: "fr") == "")
        #expect(chosen.code(of: "another", recognised: "ar") == "ar")
    }

    /// Catches an undo that leaves a book with a chosen language it did not have, or loses the one it had.
    @Test func undoBringsBackWhatWasSaid() {
        let before = ChosenLanguages().changed(["a": "ur"]), after = before.changed(["a": "fa", "b": "la"])
        #expect(after.changed(before.back(for: ["a", "b"])) == before)
        #expect(after.changed(["a": nil, "b": nil]) == ChosenLanguages())
    }
}

struct AuthorsTests {
    private func book(_ id: Int64, _ author: String) -> Book {
        Book(id: id, key: "\(id)", title: "Book \(id)", author: author, topic: "t", tags: [], autoTopic: false,
             files: [], markdown: [], folder: nil, images: 0, pages: 10, added: .distantPast)
    }

    /// Catches a click on a name that misses the books where it is written the other way round, or stands second.
    @Test func allOfOnesBooksAreFound() {
        let authors = Authors([book(1, "Bruno Munari"), book(2, "Munari, Bruno, author"), book(3, "Saglietti, Ivo, Munari, Bruno"), book(4, "Heller, Steven")])
        #expect((1...4).filter { authors.wrote("bruno munari", $0) } == [1, 2, 3])
        #expect(authors.name(of: "bruno munari") == "Bruno Munari")
    }

    /// Catches several people written surname first, or with initials, taken for one person nobody else is.
    @Test func severalPeopleArePartedAtTheRightCommas() {
        #expect(Bonds.people(in: "Preziosi, Donald, 1941-, Hitchcock, Louise").map(\.name) == ["Preziosi, Donald", "Hitchcock, Louise"])
        #expect(Bonds.people(in: "Pottmann H., Kilian A., Hofer M.").map(\.key) == ["pottmann", "kilian", "hofer"])
        #expect(Bonds.people(in: "안상수,이용제,한재준").count == 3)
        #expect(Bonds.people(in: "Jobin, Bernhard, d. 1593").map(\.key) == ["bernhard jobin"])
        #expect(Bonds.people(in: "880-01 Ikeda, Eisen, 1790-1848").map(\.name) == ["Ikeda, Eisen"])
    }

    /// Catches a book kept from its author's shelf by what the catalogue wrote around the name.
    @Test func whatIsWrittenAroundANameIsNoPartOfIt() {
        #expect(Bonds.people(in: "Edited by Bruno Munari").map(\.name) == ["Bruno Munari"])
        #expect(Bonds.people(in: "by B.G. Thomas and M.A. Hann.").map(\.key) == ["thomas", "hann"])
        #expect(Bonds.people(in: "EDITED  PUBLISHED BY VICTIONARY").map(\.key) == ["victionary"])
        #expect(Bonds.people(in: "Butterworth, Charles F. [from old catalog]").map(\.key) == ["butterworth charles"])
        #expect(Bonds.people(in: "Byrne, Oliver").map(\.name) == ["Byrne, Oliver"])
    }
}

struct WalkTests {
    /// Catches ⌘] that jumps to a topic while the labels over the shelves are languages.
    @Test func theLanguagesGoRoundToo() {
        let places = [Shelf.all, .language("en"), .language("el")]
        #expect(TopicWalk.shelf(from: .language("en"), by: 1, places: places) == .language("el"))
        #expect(TopicWalk.shelf(from: .language("el"), by: 1, places: places) == .all)
    }
}
