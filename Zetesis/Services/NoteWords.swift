import Foundation

/// The words of one note, written on in two places at once: both are kept.
enum NoteWords {
    private static let gap = "\n\n"

    /// `mine`, written here on a note that said `before`, put into a file where the note says `theirs` by now.
    static func merged(_ mine: String?, since before: String?, into theirs: String?) -> String? {
        let (new, old, there) = (plain(mine), plain(before), plain(theirs))
        if there == old || there.isEmpty || new.hasPrefix(there) || holds(new, there) { return mine }
        if new.isEmpty { return rest(of: theirs, without: before) }
        if holds(there, new) { return theirs }
        // What was here before may be a part of what is there: an earlier meeting of the two left it so.
        return replacing(old, in: there, with: new) ?? there + gap + new
    }

    /// What the file's note says apart from `before`, the words that were seen here; nil when that is all.
    static func rest(of theirs: String?, without before: String?) -> String? {
        let (old, there) = (plain(before), plain(theirs))
        if there == old || there.isEmpty { return nil }
        guard let rest = replacing(old, in: there, with: "") else { return theirs }
        return rest.isEmpty ? nil : rest
    }

    private static func holds(_ words: String, _ part: String) -> Bool { (gap + words + gap).contains(gap + part + gap) }

    /// Nil when `part` is not one of the parts of `words`.
    private static func replacing(_ part: String, in words: String, with new: String) -> String? {
        guard !part.isEmpty, let place = (gap + words + gap).range(of: gap + part + gap) else { return nil }
        let whole = gap + words + gap
        return [String(whole[..<place.lowerBound]), new, String(whole[place.upperBound...])].map(plain).filter { !$0.isEmpty }.joined(separator: gap)
    }

    /// As it can be compared: a PDF does not keep control characters, and programs end lines each in their way.
    private static func plain(_ words: String?) -> String {
        let lines = (words ?? "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let shown = lines.unicodeScalars.map { $0.value < 0x20 && $0 != "\n" ? " " : $0 }
        return String(String.UnicodeScalarView(shown)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
