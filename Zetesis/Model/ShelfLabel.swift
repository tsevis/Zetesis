import Foundation

/// What is written on a spine.
enum ShelfLabel {
    private static let cuts = [" : ", ": ", "  ", " ; ", " ("]
    private static let shortest = 6

    /// What was made of each title. NSCache may be asked from any thread.
    nonisolated(unsafe) private static let made = NSCache<NSString, NSString>()

    /// What a book's back says: nothing, for a scan's code. Kept, as a shelf asks for it at every drawing.
    static func onSpine(_ title: String) -> String {
        if let known = made.object(forKey: title as NSString) { return known as String }
        let label = isCode(title) ? "" : short(title)
        made.setObject(label as NSString, forKey: title as NSString)
        return label
    }

    /// The title without its subtitle. File names used as titles get their spaces back.
    static func short(_ title: String) -> String {
        var text = title.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        if !text.contains(where: \.isWhitespace) {
            text = text.replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression)
        }
        for cut in cuts {
            if let range = text.range(of: cut), text.distance(from: text.startIndex, to: range.lowerBound) >= shortest {
                text = String(text[..<range.lowerBound])
            }
        }
        return text
    }

    /// The title is a scan's code or a file's number ("decoratorsassist01lond", "gre_cd1"), not words.
    static func isCode(_ title: String) -> Bool {
        // Chinese and Japanese titles are written without spaces.
        guard !title.contains(where: \.isWhitespace), title.unicodeScalars.allSatisfy({ $0.value < 0x2E80 }) else { return false }
        return title.split { "-_.".contains($0) }.contains { part in
            let digits = part.count(where: \.isNumber)
            return digits >= 8 || (digits > 0 && part.contains(where: \.isLetter) && !isVolume(part))
        }
    }

    /// "vol2", "1st": a word with its number.
    private static func isVolume(_ part: Substring) -> Bool {
        part.wholeMatch(of: /(?i)(vol|v|no|tome|band|part|pt)\d{1,3}|\d{1,3}(st|nd|rd|th|s)/) != nil
    }
}
