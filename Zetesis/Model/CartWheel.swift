import Foundation

/// The wheels of the librarian's cart, photographed at a few steps of the way from one spoke to the next.
enum CartWheel {
    static let radius = 13.0, spokes = 5.0
    /// The steps there are pictures of.
    static let turns = 8

    /// Which picture shows a wheel at this place on the floor: it has turned as far as it has rolled.
    static func turn(at x: Double) -> Int {
        let spoke = x / radius * spokes / (2 * .pi)
        return min(Int((spoke - spoke.rounded(.down)) * Double(turns)), turns - 1)
    }
}
