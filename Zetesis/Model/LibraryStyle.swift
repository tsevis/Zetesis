import Foundation

/// Which library the books of the first room stand in.
enum LibraryStyle: String, CaseIterable, Identifiable, Sendable {
    /// An old national library, in smoked oak and black iron; a university's reading room, in pale ash and white stone;
    /// the stacks behind it, on slotted steel.
    case national, university, dexion

    static let key = "library.style"
    var id: Self { self }

    /// Its photograph, without its books.
    func photograph(isDark: Bool) -> String { "Hall\(rawValue.capitalized)\(isDark ? "Night" : "Day")" }
    /// How much of the light does not reach the books of a bay, as a picture.
    func shade(isDark: Bool) -> String { "Hall\(rawValue.capitalized)Shade\(isDark ? "Night" : "Day")" }
}
