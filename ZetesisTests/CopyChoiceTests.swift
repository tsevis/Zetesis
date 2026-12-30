import Foundation
import Testing

struct CopyChoiceTests {
    private func copy(_ id: Int64, _ make: CopyFacts.Make, pages: Int = 300, bytes: Int64 = 1000,
                      year: Int = 2010, byHand: Bool = false) -> CopyChoice.Copy {
        let made = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: 6, day: 1))
        return .init(id: id, isFiledByHand: byHand, facts: CopyFacts(bytes: bytes, pages: pages, make: make, made: made))
    }

    @Test func aTypesetCopyIsKeptOverAScanHoweverManyDotsTheScanHas() {
        let choice = CopyChoice.make(.copy, [copy(1, .scan(dpi: 600, isColour: true)), copy(2, .typeset)])
        #expect(choice.keep == 2)
        #expect(choice.reason == .typeset)
    }

    @Test func scansAboutAsSharpAreToldApartByTheirPages() {
        let choice = CopyChoice.make(.copy, [copy(1, .scan(dpi: 300, isColour: false), pages: 280),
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

struct SuggestedCopiesTests {
    private func copy(_ id: Int64, dpi: Int?) -> CopyChoice.Copy {
        .init(id: id, isFiledByHand: false,
              facts: dpi.map { CopyFacts(bytes: 1000, pages: 300, make: .scan(dpi: $0, isColour: false), made: nil) })
    }

    @Test func theMarkedCopyOfEveryGroupStays() {
        let all = SuggestedCopies.of([.init(kind: .copy, copies: [copy(1, dpi: 150), copy(2, dpi: 600), copy(3, dpi: 200)]),
                                      .init(kind: .file, copies: [copy(4, dpi: 600), copy(5, dpi: 150)])])
        #expect(all.decisions == [.init(keep: 2, others: [1, 3]), .init(keep: 4, others: [5])])
        #expect(all.left == 0)
    }

    /// Two editions are two books, and only the person can tell of a doubtful group whether it is one.
    @Test func onlyCopiesOfOneEditionAreTaken() {
        let kinds: [LibraryReport.Kind] = [.text, .edition, .contained]
        for kind in kinds {
            let all = SuggestedCopies.of([.init(kind: kind, copies: [copy(1, dpi: 150), copy(2, dpi: 600)])])
            #expect(all.decisions.isEmpty && all.left == 1, "\(kind)")
        }
    }

    /// A file that could not be read may be the best of them, and alike copies carry no ribbon.
    @Test func aGroupThatIsNotFullyKnownIsLeftToThePerson() {
        let all = SuggestedCopies.of([.init(kind: .copy, copies: [copy(1, dpi: 150), copy(2, dpi: 600), copy(3, dpi: nil)]),
                                      .init(kind: .copy, copies: [copy(4, dpi: 300), copy(5, dpi: 300)])])
        #expect(all.kept.isEmpty && all.others.isEmpty)
        #expect(all.left == 2)
    }

    /// What leaves must have nothing that stays behind lacks: a PDF does not go because its EPUB is there twice.
    @Test func aCopyWithAnotherFormatIsNotTaken() {
        let pdf = CopyFacts(bytes: 1000, pages: 300, make: .scan(dpi: 600, isColour: false), made: nil)
        let worse = CopyFacts(bytes: 1000, pages: 300, make: .scan(dpi: 150, isColour: false), made: nil)
        let kept = CopyChoice.Copy(id: 1, isFiledByHand: false, facts: pdf, formats: ["pdf"])
        #expect(SuggestedCopies.of([.init(kind: .copy, copies: [kept, .init(id: 2, isFiledByHand: false, facts: worse, formats: ["pdf", "epub"])])]).left == 1)
        #expect(SuggestedCopies.of([.init(kind: .copy, copies: [kept, .init(id: 2, isFiledByHand: false, facts: worse, formats: ["pdf"])])]).others == [2])
    }

    /// A PDF that does not open is damaged, and its size and date may still speak for it.
    @Test func aGroupWithAPDFThatDoesNotOpenIsLeftToThePerson() {
        let damaged = CopyFacts(bytes: 10, pages: 300, make: .unknown, made: nil)
        let group = SuggestedCopies.Group(kind: .copy, copies: [copy(1, dpi: 300), .init(id: 2, isFiledByHand: false, facts: damaged, formats: ["pdf"])])
        #expect(SuggestedCopies.of([group]).left == 1)
    }

    /// The report said that they are one file; one of them was replaced since.
    @Test func filesOfAnotherSizeAreNotOneFile() {
        let copies = [1000, 1001].enumerated().map { n, bytes in
            CopyChoice.Copy(id: Int64(n), isFiledByHand: false, facts: CopyFacts(bytes: bytes, pages: 300, make: .typeset, made: nil))
        }
        #expect(SuggestedCopies.of([.init(kind: .file, copies: copies)]).left == 1)
    }

    /// Book 2 is the best of one group and the worst of the next: taken together, only book 3 would stay of the first two.
    @Test func aBookInTwoGroupsIsDecidedOnce() {
        let all = SuggestedCopies.of([.init(kind: .copy, copies: [copy(1, dpi: 150), copy(2, dpi: 300)]),
                                      .init(kind: .file, copies: [copy(2, dpi: 300), copy(3, dpi: 600)])])
        #expect(all.kept == [2])
        #expect(all.others == [1])
        #expect(all.left == 1)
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
