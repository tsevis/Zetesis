import Foundation

/// Where a letter stands in the book: its page, and its place in the page's own text in UTF-16 units.
struct SpokenPlace: Equatable, Sendable {
    let page: Int
    let offset: Int
}

/// Words for the voice, each unit of them with the place it was read from: what is said is not letter for
/// letter what is printed, and may begin on one page and end on the next.
struct SpokenSentence: Equatable, Sendable {
    var text = ""
    /// One for every UTF-16 unit of `text`.
    var places: [SpokenPlace] = []

    /// The part of each page that a range of the spoken text was read from.
    func ranges(of spoken: NSRange) -> [Int: NSRange] {
        guard let range = Range(spoken), range.lowerBound >= 0 else { return [:] }
        return places[min(range.lowerBound, places.count)..<min(range.upperBound, places.count)].reduce(into: [:]) { found, place in
            let letter = NSRange(location: place.offset, length: 1)
            found[place.page] = found[place.page].map { NSUnionRange($0, letter) } ?? letter
        }
    }

    var all: NSRange { NSRange(location: 0, length: places.count) }

    func adding(_ letters: String, at place: SpokenPlace) -> SpokenSentence {
        SpokenSentence(text: text + letters, places: places + Array(repeating: place, count: letters.utf16.count))
    }

    /// A part of it without the space round it; nil where nothing in it can be said.
    func part(_ range: Range<String.Index>) -> SpokenSentence? {
        let kept = text[range]
        guard kept.contains(where: { $0.isLetter || $0.isNumber }), let first = kept.firstIndex(where: { !$0.isWhitespace }),
              let last = kept.lastIndex(where: { !$0.isWhitespace }) else { return nil }
        let units = NSRange(first...last, in: text)
        return SpokenSentence(text: String(text[first...last]), places: Array(places[units.location..<NSMaxRange(units)]))
    }
}
