import CoreGraphics

/// Where things stand in the photographs of the shop window, in points counted from the corner of their middle part.
enum WindowPlace {
    /// The front of the shop goes on at both sides, for the widest windows.
    static let picture = CGRect(x: -576, y: 0, width: 3072, height: 1290)
    /// What is seen of a photograph where the window's shape allows it; the rest may fall outside its edges.
    static let needed = CGRect(x: 190, y: 10, width: 1540, height: 1275)

    /// How large the photograph is and where its counting begins, for it to fill all of a room.
    static func filling(_ room: CGSize) -> (scale: Double, origin: CGPoint) {
        let whole = min(room.width / needed.width, room.height / needed.height)
        let scale = max(whole, room.width / picture.width, room.height / picture.height)
        func start(_ length: Double, _ middle: Double, _ low: Double, _ high: Double) -> Double {
            min(max(length / 2 - middle * scale, length - high * scale), -low * scale)
        }
        return (scale, CGPoint(x: start(room.width, needed.midX, picture.minX, picture.maxX),
                               y: start(room.height, needed.midY, picture.minY, picture.maxY)))
    }

    static let sign = CGRect(x: 260, y: 42, width: 1400, height: 130)
    static let signSize = 50.0, noteSize = 17.0, freeSize = 30.0
    /// The ledge, on either side of the block of stone in its middle.
    static let left = CGRect(x: 300, y: 560, width: 516, height: 232)
    static let right = CGRect(x: 1104, y: 560, width: 516, height: 232)
    static let hero = CGRect(x: 838, y: 410, width: 244, height: 318)
    static let ledgeFront = 829.0, heroFront = 768.0
    /// The pane, inside its frame, and the round of its upper corners.
    static let glass = CGRect(x: 229, y: 213, width: 1462, height: 643)
    static let glassRound = 98.0
    /// The bell on the wall under the window, beside the cart, and the words under it.
    static let bell = CGRect(x: 1548, y: 884, width: 156, height: 156)
    static let bellNote = CGRect(x: 1536, y: 1040, width: 200, height: 74)
    /// The cart, whose front board hides the feet of its books.
    static let cart = CGRect(x: 424, y: 950, width: 1072, height: 206)
    static let cartEdge = 1147.0, cartFront = 1177.0
}
