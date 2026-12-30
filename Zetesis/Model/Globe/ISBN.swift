import Foundation

/// The ISBNs a book prints of itself, by the rules of the engine (EngineSwift/ISBN.swift).
enum ISBN {
    /// A page with more of them lists other books; one at the end of a book does so sooner.
    static let most = 6, mostAtBack = 3

    /// Thirteen digits, from either length; nil when the check digit is wrong.
    static func full(_ number: String) -> String? {
        let digits = number.uppercased().filter { $0.isASCII && ($0.isNumber || $0 == "X") }
        if digits.count == 13, digits.hasPrefix("978") || digits.hasPrefix("979"), digits.allSatisfy(\.isNumber) {
            return check(digits.dropLast()) == digits.last ? digits : nil
        }
        guard digits.count == 10, digits.dropLast().allSatisfy(\.isNumber) else { return nil }
        let total = digits.enumerated().reduce(0) { $0 + ($1.element == "X" ? 10 : $1.element.wholeNumberValue ?? 0) * (10 - $1.offset) }
        let twelve = "978" + digits.dropLast()
        return total % 11 == 0 ? twelve + String(check(twelve[...])) : nil
    }

    static func onPage(_ text: String, most: Int = most) -> Set<String> {
        guard text.range(of: "ISBN", options: .caseInsensitive) != nil else { return [] }
        let number = /(?:97[89][\s\-–‐]?)?(?:[0-9][\s\-–‐]?){9}[0-9Xx]/
        let found = Set(text.matches(of: number).compactMap { full(String($0.output)) })
        return found.count <= most ? found : []
    }

    private static func check(_ twelve: Substring) -> Character {
        let sum = twelve.enumerated().reduce(0) { $0 + ($1.element.wholeNumberValue ?? 0) * ($1.offset % 2 == 1 ? 3 : 1) }
        return Character(String((10 - sum % 10) % 10))
    }
}
