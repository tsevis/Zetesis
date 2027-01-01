import Foundation

/// What a person said of the books' languages, kept per library in the user defaults.
enum ChosenLanguagesStore {
    static func load(for library: URL) -> ChosenLanguages { ChosenLanguages(codes: DecisionStore.standard.load(.chosenLanguages, for: library) ?? [:]) }

    static func save(_ chosen: ChosenLanguages, for library: URL) { DecisionStore.standard.keep(chosen.codes, as: .chosenLanguages, for: library) }
}
