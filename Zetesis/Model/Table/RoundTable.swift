import CoreGraphics

/// Where the table's photograph and the books on it stand in a room of some size. Metres are those of
/// Scripts/art/spaces/roundtable.py, which made the photograph.
struct RoundTable: Equatable, Sendable {
    /// Books that find a place on each side; the others wait for their turn.
    static let seats = 5
    private static let across = 1.8, picture = CGSize(width: 4.68, height: 3.12)
    /// Of the table's half width: how far out the books lie, how large they are, and the one in the middle.
    private static let ring = 0.80, cover = CGSize(width: 0.185, height: 0.216)
    private static let host = CGSize(width: 0.42, height: 0.44), hostAt = 0.05
    /// From one book to the next, down the sides and along the top and the bottom.
    private static let stepDown = 0.232, stepAlong = 0.193

    let room: CGSize
    let centre: CGPoint
    /// Half the table's width, in points.
    let radius: Double
    let photograph: CGRect

    /// - Parameter top: what floats over the room's upper edge; the table keeps clear of it.
    init(room: CGSize, top: Double) {
        self.room = room
        centre = CGPoint(x: room.width / 2, y: (room.height + top) / 2)
        let fits = min(room.width * 0.96, (room.height - top) * 0.965) / Self.across
        // The floor goes to every edge of the room, however wide or narrow it is.
        let covers = max(room.width / Self.picture.width, 2 * max(centre.y, room.height - centre.y) / Self.picture.height)
        let scale = max(fits, covers, 1)
        radius = scale * Self.across / 2
        photograph = CGRect(x: centre.x - scale * Self.picture.width / 2, y: centre.y - scale * Self.picture.height / 2,
                            width: scale * Self.picture.width, height: scale * Self.picture.height)
    }

    /// The largest a cover in the middle may be, and where its own middle is.
    var hostBox: CGRect { box(at: CGPoint(x: 0, y: Self.hostAt), Self.host) }

    /// The place of one of the `count` books on a side, the largest its cover may be.
    func box(_ side: Company.Side, _ index: Int, of count: Int) -> CGRect {
        let off = Double(index) - Double(count - 1) / 2
        let (down, along) = (off * Self.stepDown, off * Self.stepAlong)
        let out = { (off: Double) in (Self.ring * Self.ring - off * off).squareRoot() }
        let at = switch side {
        case .leansOn: CGPoint(x: -out(down), y: -down)
        case .leansOnIt: CGPoint(x: out(down), y: -down)
        case .author: CGPoint(x: along, y: out(along))
        case .alike: CGPoint(x: along, y: -out(along))
        }
        return box(at: at, Self.cover)
    }

    /// Where the words of a side stand: between its books and the middle.
    func words(_ side: Company.Side) -> CGRect {
        switch side {
        case .leansOn: box(at: CGPoint(x: -0.455, y: Self.hostAt), CGSize(width: 0.42, height: 0.3))
        case .leansOnIt: box(at: CGPoint(x: 0.455, y: Self.hostAt), CGSize(width: 0.42, height: 0.3))
        case .author: box(at: CGPoint(x: 0, y: 0.545), CGSize(width: 0.58, height: 0.2))
        case .alike: box(at: CGPoint(x: 0, y: -0.555), CGSize(width: 0.58, height: 0.2))
        }
    }

    /// Under the middle, for the name of the book there.
    var name: CGRect { box(at: CGPoint(x: 0, y: -0.31), CGSize(width: 0.9, height: 0.24)) }

    /// `at` is measured from the middle of the table, upwards, in half widths of it; so is `size`.
    private func box(at: CGPoint, _ size: CGSize) -> CGRect {
        let (width, height) = (size.width * radius, size.height * radius)
        return CGRect(x: centre.x + at.x * radius - width / 2, y: centre.y - at.y * radius - height / 2, width: width, height: height)
    }

    /// A cover of these proportions in a box, as large as it goes.
    static func cover(_ aspect: Double, in box: CGRect) -> CGRect {
        let width = min(box.width, box.height * aspect), height = width / aspect
        return CGRect(x: box.midX - width / 2, y: box.midY - height / 2, width: width, height: height)
    }
}
