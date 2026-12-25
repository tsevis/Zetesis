import Testing

struct TopicSpellingTests {
    /// "Φωτογραφία" with its accent as one letter, and as a letter followed by the accent. The app sees
    /// one name; the engine compares bytes and sees two topics.
    private static let composed = "\u{03A6}\u{03C9}\u{03C4}\u{03BF}\u{03B3}\u{03C1}\u{03B1}\u{03C6}\u{03AF}\u{03B1}"
    private static let decomposed = "\u{03A6}\u{03C9}\u{03C4}\u{03BF}\u{03B3}\u{03C1}\u{03B1}\u{03C6}\u{03B9}\u{0301}\u{03B1}"

    /// A topic typed in the sidebar must reach the engine as the topic's books already spell it,
    /// or the books moved to it become a second topic there.
    @Test func aTopicIsWrittenAsItsBooksSpellIt() {
        let spelled = TopicList.spellings(of: [Self.decomposed, Self.decomposed, Self.composed, "Cinema"])
        #expect(spelled[Self.composed].map { Array($0.unicodeScalars) } == Array(Self.decomposed.unicodeScalars))
        #expect(spelled["Cinema"] == "Cinema")
    }
}
