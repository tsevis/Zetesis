import Foundation

/// The season outside the shop window.
enum Season: String, CaseIterable, Sendable {
    case winter, spring, summer, autumn

    /// Where December is summer.
    private static let southern: Set<String> = ["AR", "AU", "BO", "BR", "CL", "NZ", "PE", "PY", "UY", "ZA"]

    init(_ date: Date, calendar: Calendar = .current, region: String? = Locale.current.region?.identifier) {
        let quarter = calendar.component(.month, from: date) % 12 / 3
        let isSouthern = region.map(Self.southern.contains) ?? false
        self = Self.allCases[(quarter + (isSouthern ? 2 : 0)) % 4]
    }
}
