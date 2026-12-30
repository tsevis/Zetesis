import Foundation

/// What a person said of the books' languages, kept per library in the user defaults.
enum ChosenLanguagesStore {
    private static let key = "chosenLanguages"

    static func load(for library: URL) -> ChosenLanguages { ChosenLanguages(codes: all()[id(of: library)] ?? [:]) }

    static func save(_ chosen: ChosenLanguages, for library: URL) {
        UserDefaults.standard.set(all().merging([id(of: library): chosen.codes]) { _, new in new }, forKey: key)
    }

    private static func all() -> [String: [String: String]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String: String]] ?? [:]
    }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
