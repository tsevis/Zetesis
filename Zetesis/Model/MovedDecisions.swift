import Foundation

/// Decisions kept by the books' keys, when the files of some books went elsewhere. `moves` has the new key by the old one.
extension Dictionary where Key == String {
    /// What was said of the new place since is the later word and stays; nothing stays under the old one.
    func following(_ moves: [String: String]) -> Self {
        moves.sorted { $0.key < $1.key }.reduce(into: self) { all, move in
            guard let said = all.removeValue(forKey: move.key) else { return }
            if all[move.value] == nil { all[move.value] = said }
        }
    }
}

extension [String] {
    /// Each in the place it had; one that is there already is not put twice.
    func following(_ moves: [String: String]) -> Self {
        let here = Set(self)
        var given: Set<String> = []
        return compactMap { key in
            guard let new = moves[key] else { return key }
            return here.contains(new) || !given.insert(new).inserted ? nil : new
        }
    }
}

extension ChosenLanguages {
    func following(_ moves: [String: String]) -> ChosenLanguages { ChosenLanguages(codes: codes.following(moves)) }
}
