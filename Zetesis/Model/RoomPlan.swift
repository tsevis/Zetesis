/// The house the rooms are in. Those on one floor have a door between them; the galaxy is over the roof, and the books
/// that wait to be put in order are on the floor below. The round table is on the floor of the others.
enum RoomPlan {
    /// How one goes from a room to another.
    enum Way: Equatable, Sendable {
        /// Through a door, to the left or to the right.
        case left, right
        /// Up over the roof and down from it, or by a floor.
        case toRoof, fromRoof, down, up
        /// Not to another room but nearer to the same books, and back.
        case nearer, farther
    }

    static func way(from: Room, to: Room, hasStars: Bool) -> Way {
        switch (from, to) {
        case (.library, .shelves): .nearer
        case (.shelves, .library): .farther
        case (_, .galaxy) where hasStars: .toRoof
        case (.galaxy, _) where hasStars: .fromRoof
        case (_, .sorting): .down
        case (.sorting, _): .up
        default: from.rawValue < to.rawValue ? .right : .left
        }
    }
}
