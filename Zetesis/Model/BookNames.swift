import Foundation

/// A book's title and author as they are read on screen. They come from the names of files, which cannot hold a colon
/// and have two spaces in its place, and in which a book of no known author has "Unknown".
enum BookNames {
    /// A subtitle of a catalogue begins with a small letter or an article. After any other two spaces stood perhaps
    /// an "&", so they are left as they are.
    private static let articles: Set<String> = ["a", "an", "the"]
    private static let nobody: Set<String> = ["unknown", "author unknown", "unknown author", "etc.", "etc", "various"]
    private static let gap = "  "

    static func title(_ raw: String) -> String {
        let whole = raw.trimmingCharacters(in: .whitespaces)
        guard let gap = whole.range(of: gap) else { return whole }
        let after = whole[gap.upperBound...], first = after.prefix { !$0.isWhitespace }
        let isSubtitle = first.first?.isLowercase == true || articles.contains(first.lowercased())
            || (first.first?.isNumber == true && first.endIndex < after.endIndex)
        guard isSubtitle, whole[..<gap.lowerBound].last?.isPunctuation == false else { return whole }
        return whole[..<gap.lowerBound] + ": " + after
    }

    /// Empty for nobody, and for the site a file was fetched from.
    static func author(_ raw: String) -> String {
        let name = raw.trimmingCharacters(in: .whitespaces)
        let isSite = name.range(of: #"\b(z-?library|z-lib|1lib)\."#, options: [.regularExpression, .caseInsensitive]) != nil
        return isSite || nobody.contains(name.lowercased()) ? "" : name
    }
}
