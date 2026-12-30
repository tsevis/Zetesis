import Foundation
import zlib

/// The same book in more than one file, told by the text the files share, whatever they are called (Engine/duplicates.py).
/// A book is reduced to a sketch: the hashes of the five-word phrases that begin with one of a fixed sample of words.
enum BookSketch {
    private static let phrase = 5, sampleOneIn: UInt = 23, maxSketch = 4000
    /// Shorter words begin too many phrases that every book has.
    private static let minWord = 5
    /// A phrase in more books than this is a formula, not a copy.
    private static let maxBooksPerPhrase = 8, minShared = 5
    private static let word = Pattern(#"[^\W\d_]+"#)

    private static func hash(_ bytes: ArraySlice<UInt8>) -> UInt32 {
        bytes.withUnsafeBufferPointer { UInt32(truncatingIfNeeded: crc32(0, $0.baseAddress, uInt($0.count))) }
    }

    /// The hashes of a page's phrases.
    static func page(_ text: Letters) -> Set<UInt32> {
        // The words one after another with a space between, and where each begins and ends.
        var bytes: [UInt8] = [], words: [(start: Int, end: Int, letters: Int)] = [], isInWord = false
        for letter in text.lowered {
            let traits = letter.traits
            guard traits.contains(.alphanumeric), !traits.contains(.decimal) else { isInWord = false; continue }
            if !isInWord {
                if !bytes.isEmpty { bytes.append(0x20) }
                words.append((bytes.count, bytes.count, 0))
                isInWord = true
            }
            bytes.append(contentsOf: UTF8.encode(letter)!)
            words[words.count - 1].end = bytes.count
            words[words.count - 1].letters += 1
        }
        guard words.count >= phrase else { return [] }
        return (0...(words.count - phrase)).reduce(into: Set()) { found, n in
            guard words[n].letters >= minWord, UInt(hash(bytes[words[n].start..<words[n].end])) % sampleOneIn == 0 else { return }
            found.insert(hash(bytes[words[n].start..<words[n + phrase - 1].end]))
        }
    }

    /// The smallest hashes: the same ones are kept in every copy.
    static func trimmed(_ sketch: Set<UInt32>) -> [UInt32] { Array(sketch.sorted().prefix(maxSketch)) }

    struct Pair: Hashable { let a: Int64, b: Int64 }

    /// For the pairs of books with phrases in common, in order: how many, and what share of the shorter sketch.
    static func shared(_ sketches: [(book: Int64, sketch: [UInt32])]) -> [(pair: Pair, share: Double, count: Int)] {
        let sizes = Dictionary(uniqueKeysWithValues: sketches.map { ($0.book, $0.sketch.count) })
        var counts: [Pair: Int] = [:]
        // Each phrase with the place of its book, in one number, so that the books of one phrase stand together.
        let order = sketches.map(\.book).sorted(), places = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, UInt64($0)) })
        var phrases: [UInt64] = []
        phrases.reserveCapacity(sizes.values.reduce(0, +))
        for (book, sketch) in sketches { for phrase in sketch { phrases.append(UInt64(phrase) << 32 | places[book]!) } }
        phrases.sort()
        var start = 0
        while start < phrases.count {
            var end = start + 1
            while end < phrases.count, phrases[end] >> 32 == phrases[start] >> 32 { end += 1 }
            if (2...maxBooksPerPhrase).contains(end - start) {
                for a in start..<end { for b in (a + 1)..<end { counts[Pair(a: order[Int(UInt32(truncatingIfNeeded: phrases[a]))], b: order[Int(UInt32(truncatingIfNeeded: phrases[b]))]), default: 0] += 1 } }
            }
            start = end
        }
        return counts.filter { $0.value >= minShared }.sorted { ($0.key.a, $0.key.b) < ($1.key.a, $1.key.b) }
            .map { ($0.key, Double($0.value) / Double(min(sizes[$0.key.a]!, sizes[$0.key.b]!)), $0.value) }
    }
}
