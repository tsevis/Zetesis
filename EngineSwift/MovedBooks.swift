import Foundation

/// Tells the app where books went that it has decisions of a person on, and that are not where they were. They are known
/// by what their files hold, as for the topics (TopicTrail). Nothing is written.
enum MovedBooks {
    /// Takes the keys the app no longer finds; answers with the key each of them has now. Those that are still there,
    /// that nothing is known of, or that may be any of several books are left out.
    static func answer(_ input: Data, home: EngineHome) throws -> Data {
        let asked = try JSONDecoder().decode([String].self, from: input)
        return try JSONEncoder().encode(places(of: asked, home: home))
    }

    static func places(of asked: [String], home: EngineHome) throws -> [String: String] {
        guard !asked.isEmpty, try !home.marksFolder.isMissing() else { return [:] }
        let present = try TextReading.Book.all(home: home).map(\.key), known = Set(present)
        let gone = asked.filter { !known.contains(ExactText($0)) }.compactMap { BookMarks.read(ExactText($0), home: home) }
        guard !gone.isEmpty else { return [:] }
        let wanted = Set(gone.flatMap(\.marks))
        let candidates = present.compactMap { BookMarks.read($0, home: home) }.filter { !wanted.isDisjoint(with: $0.marks) }
        return Dictionary(gone.compactMap { old in
            let alike = candidates.filter(old.isAlike).map(\.key).sorted()
            let namesakes = alike.filter { PosixPath($0).name == PosixPath(old.key).name }
            // Where several hold the same, only the name can say which of them it is.
            return (namesakes.count == 1 ? namesakes.first : alike.count == 1 ? alike.first : nil).map { (old.key, $0) }
        }) { first, _ in first }
    }
}
