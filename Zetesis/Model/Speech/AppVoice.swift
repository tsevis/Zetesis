import Foundation

/// A voice of the Mac, or one of Piper's, that can read a book.
struct AppVoice: Identifiable, Equatable, Sendable {
    static let greek = "el"

    enum Quality: Int, Sendable { case usual = 1, enhanced, premium }

    let id: String
    let name: String
    /// With its country: "en-GB".
    let language: String
    let quality: Quality

    var code: String { SpokenLanguage.code(language) }
    var isSiri: Bool { id.contains(".siri.") }
    var isPiper: Bool { PiperVoice.isOne(id) }
    /// Voices made for screen readers and for fun, not for a book.
    var isForBooks: Bool { !id.contains(".eloquence.") && !id.contains(".speech.synthesis.voice.") }
    /// Its name alone: macOS adds how good it is, "Melina (Enhanced)", in the Mac's own language.
    var bareName: String {
        guard quality != .usual, name.hasSuffix(")"), let open = name.lastIndex(of: "(") else { return name }
        return name[..<open].trimmingCharacters(in: .whitespaces)
    }

    /// The country whose voice is the first choice, for a language spoken in several.
    private static let homes = ["en": "en-US", "fr": "fr-FR", "es": "es-ES", "pt": "pt-PT", "nl": "nl-NL"]

    /// The smallest form of a voice, which macOS lists beside the better one.
    private var isSmallest: Bool { id.contains(".super-compact.") }

    /// The voices for books, the best of each language first, each once.
    static func shelf(_ all: [AppVoice]) -> [AppVoice] {
        let sorted = all.filter(\.isForBooks).sorted {
            ($0.quality.rawValue, $1.isSmallest ? 1 : 0, $1.name) > ($1.quality.rawValue, $0.isSmallest ? 1 : 0, $0.name)
        }
        return sorted.reduce(into: []) { kept, voice in
            let isThere = kept.contains { ($0.name, $0.language, $0.quality) == (voice.name, voice.language, voice.quality) }
            if !isThere { kept.append(voice) }
        }
    }

    /// The voice chosen for a language if it is still on the Mac, or else the best one: of two as good, the one
    /// macOS itself would use, unless it is of another country than the language's first.
    static func pick(for code: String, from shelf: [AppVoice], chosen: String?, usual: String?) -> AppVoice? {
        let able = shelf.filter { $0.code == code }
        if let voice = able.first(where: { $0.id == chosen }) { return voice }
        guard let best = able.first else { return nil }
        let equals = able.filter { $0.quality == best.quality }
        let atHome = equals.filter { $0.language == homes[code] }, first = atHome.isEmpty ? equals : atHome
        return first.first { $0.id == usual } ?? first.first
    }
}

/// A voice macOS offers for download, better than the one it comes with. It has no way to tell an app which there
/// are: these are the best of its own list of voices, by language.
struct BetterVoice: Equatable, Sendable {
    let name: String
    let quality: AppVoice.Quality

    private static let all: [String: BetterVoice] = [
        "el": .init(name: "Melina", quality: .enhanced), "en": .init(name: "Ava", quality: .premium),
        "it": .init(name: "Federica", quality: .premium), "de": .init(name: "Anna", quality: .premium),
        "fr": .init(name: "Audrey", quality: .premium), "es": .init(name: "Marisol", quality: .premium),
        "pt": .init(name: "Joana", quality: .enhanced), "nl": .init(name: "Xander", quality: .enhanced),
        "uk": .init(name: "Lesya", quality: .enhanced),
    ]

    /// What would read a language better than the voices here; nil where one as good is here already.
    static func forLanguage(_ code: String, having shelf: [AppVoice]) -> BetterVoice? {
        all[code].flatMap { $0.quality.rawValue > best(code, in: shelf) ? $0 : nil }
    }

    /// The languages, of those waited for, that have a better voice than before.
    static func arrived(from before: [AppVoice], to after: [AppVoice], awaited: Set<String>) -> Set<String> {
        awaited.filter { best($0, in: after) > best($0, in: before) }
    }

    private static func best(_ code: String, in shelf: [AppVoice]) -> Int {
        shelf.filter { $0.code == code }.map(\.quality.rawValue).max() ?? 0
    }
}

/// How fast the voice reads.
enum SpokenSpeed {
    static let usual = 1.0
    /// macOS counts speed on a scale of its own; these rates come near the speeds they stand for.
    private static let rates: [(speed: Double, rate: Float)] = [(0.75, 0.24), (1, 0.5), (1.25, 0.54), (1.5, 0.585), (1.75, 0.635), (2, 0.67)]

    static let all = rates.map(\.speed)
    static func rate(_ speed: Double) -> Float { rates.first { $0.speed == speed }?.rate ?? 0.5 }
    static func name(_ speed: Double) -> String { speed.formatted(.number.precision(.fractionLength(0...2))) + "×" }
}
