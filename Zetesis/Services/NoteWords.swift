import Foundation

/// The words of one note, written on in two places at once: both are kept, paragraph by paragraph.
enum NoteWords {
    private static let gap = "\n\n"

    /// `mine`, written here on a note that said `before`, put into a file where the note says `theirs` by now.
    /// What was taken out here goes, what was written here comes in, and all the rest of `theirs` stays.
    static func merged(_ mine: String?, since before: String?, into theirs: String?) -> String? {
        let (new, old, there) = (paragraphs(mine), paragraphs(before), paragraphs(theirs))
        if there == old || there.isEmpty { return mine }
        let gone = old.without(new), written = new.without(old).without(there.without(old))
        if gone.isEmpty, written.isEmpty { return theirs }
        var result = there.map { [$0] }
        var places: [Int] = []
        for paragraph in gone {
            guard let place = result.firstIndex(of: [paragraph]) else { continue }
            result[place] = []
            places.append(place)
        }
        if places.isEmpty { result.append(written) } else {
            for (number, paragraph) in written.enumerated() { result[places[min(number, places.count - 1)]].append(paragraph) }
        }
        return result.flatMap(\.self).joined(separator: gap)
    }

    /// What the file's note says that `before`, the words that were seen here, did not; nil when there is nothing.
    static func unseen(in theirs: String?, since before: String?) -> String? {
        let old = paragraphs(before), there = paragraphs(theirs)
        let unseen = there.filter { paragraph in !old.contains { $0.contains(paragraph) } }
        return unseen.isEmpty ? nil : unseen.joined(separator: gap)
    }

    /// As they can be compared: a PDF does not keep control characters, and programs end lines each in their way.
    private static func paragraphs(_ words: String?) -> [String] {
        let lines = (words ?? "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let shown = String(String.UnicodeScalarView(lines.unicodeScalars.map { $0.value < 0x20 && $0 != "\n" ? " " : $0 }))
        return shown.components(separatedBy: gap).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

private extension [String] {
    /// Each of `others` takes away one that is the same.
    func without(_ others: [String]) -> [String] {
        others.reduce(into: self) { left, other in
            if let place = left.firstIndex(of: other) { left.remove(at: place) }
        }
    }
}
