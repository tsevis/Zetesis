import CoreGraphics

/// Where a card that answers a click stands, so that all of it is inside the room.
enum MenuPlace {
    /// The card's middle: its corner at the click when there is room, pushed inwards when there is not.
    static func middle(of card: CGSize, at click: CGPoint, in room: CGSize, gap: CGFloat = 12) -> CGPoint {
        func along(_ click: CGFloat, _ card: CGFloat, _ room: CGFloat) -> CGFloat {
            let corner = min(click + gap, room - gap - card)
            return max(corner, gap) + card / 2
        }
        return CGPoint(x: along(click.x, card.width, room.width), y: along(click.y, card.height, room.height))
    }
}
