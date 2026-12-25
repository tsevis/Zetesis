import Foundation
import Testing

struct CopyChoiceTests {
    private func copy(_ id: Int64, _ make: CopyFacts.Make, pages: Int = 300, bytes: Int64 = 1000,
                      year: Int = 2010, byHand: Bool = false) -> CopyChoice.Copy {
        let made = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: 6, day: 1))
        return .init(id: id, isFiledByHand: byHand, facts: CopyFacts(bytes: bytes, pages: pages, make: make, made: made))
    }

    @Test func aTypesetCopyIsKeptOverAScanHoweverManyDotsTheScanHas() {
        let choice = CopyChoice.make(.text, [copy(1, .scan(dpi: 600, isColour: true)), copy(2, .typeset)])
        #expect(choice.keep == 2)
        #expect(choice.reason == .typeset)
    }

    @Test func scansAboutAsSharpAreToldApartByTheirPages() {
        let choice = CopyChoice.make(.text, [copy(1, .scan(dpi: 300, isColour: false), pages: 280),
                                             copy(2, .scan(dpi: 290, isColour: false), pages: 320)])
        #expect(choice.keep == 2)
        #expect(choice.reason == .longer(pages: 320, against: 280))
        #expect(choice.isEquallySharp)
    }

    @Test func ofTwoEditionsTheNewerIsKeptBeforeTheLonger() {
        let choice = CopyChoice.make(.edition, [copy(1, .typeset, pages: 400, year: 2004), copy(2, .typeset, pages: 380, year: 2019)])
        #expect(choice.keep == 2)
        #expect(choice.reason == .newer(year: 2019, against: 2004))
    }

    @Test func ofTheSameFileTwiceTheOneAPersonFiledIsKept() {
        let choice = CopyChoice.make(.file, [copy(1, .typeset), copy(2, .typeset, byHand: true)])
        #expect(choice.keep == 2)
        #expect(choice.reason == .filedByHand)
    }

    @Test func aCopyWhoseFileCannotBeReadIsNeverTheOneToKeep() {
        let unread = CopyChoice.Copy(id: 1, isFiledByHand: true, facts: nil)
        let choice = CopyChoice.make(.text, [unread, copy(2, .scan(dpi: 150, isColour: false))])
        #expect(choice.keep == 2)
    }
}

struct DuplicateShelvingTests {
    private func book(_ id: Int64) -> Book {
        Book(id: id, key: "k\(id)", title: "t\(id)", author: "", topic: "", tags: [], autoTopic: false, files: [],
             markdown: [], folder: nil, images: 0, pages: 1, added: .distantPast)
    }

    @Test func copiesStandAfterTheFirstOfTheirGroup() {
        let shelf = DuplicateShelving.together([1, 2, 3, 4, 5].map(book), groups: [[4, 2], [9, 5]])
        #expect(shelf.map(\.id) == [1, 2, 4, 3, 5])
    }

    @Test func aGroupIsNeverBrokenAcrossTwoDecks() {
        let decks = DuplicateShelving.decks([40, 40, 40, 200], width: 100, gap: 10)
        #expect(decks == [[0, 1], [2], [3]])
    }
}
