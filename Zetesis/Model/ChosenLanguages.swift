import Foundation

/// The languages that a person said some books are in, by the books' keys. They are kept apart from what was recognised:
/// a book that is read anew does not lose the person's word.
struct ChosenLanguages: Equatable, Sendable {
    private(set) var codes: [String: String] = [:]

    /// The person's word, or else what was recognised.
    func code(of key: String, recognised: String) -> String { codes[key] ?? recognised }

    /// With these said anew; nil takes the person's word back.
    func changed(_ changes: [String: String?]) -> ChosenLanguages {
        ChosenLanguages(codes: changes.reduce(into: codes) { $0[$1.key] = $1.value })
    }

    /// The changes that bring these books back to what is said of them now.
    func back(for keys: [String]) -> [String: String?] {
        Dictionary(uniqueKeysWithValues: Set(keys).map { ($0, codes[$0]) })
    }

    /// The languages to choose from, besides those of the library: the ones books are most often in, old ones too.
    static let offered = ["ar", "bg", "bn", "ca", "cop", "cs", "cy", "da", "de", "el", "en", "es", "et", "eu", "fa", "fi", "fr", "ga", "gl", "grc",
                          "he", "hi", "hr", "hu", "hy", "id", "is", "it", "ja", "ka", "ko", "la", "lt", "lv", "mk", "ms", "nb", "nl", "ota", "pl",
                          "pt", "ro", "ru", "sa", "sk", "sl", "sq", "sr", "sv", "sw", "syr", "ta", "th", "tr", "uk", "ur", "vi", "yi", "zh"]
}
