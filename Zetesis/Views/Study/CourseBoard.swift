import SwiftUI

/// The board of the classroom behind the papers, as it was photographed (Scripts/art/spaces/classroom.py): pale by day,
/// slate by night, with its chalk on a sill at the foot of the room.
struct CourseBoard: View {
    @Environment(\.colorScheme) private var colorScheme

    /// The picture's width for its height, and how much of the height the sill and what lies on it take.
    private static let aspect = 1.6, sill = 0.08

    var body: some View {
        GeometryReader { room in
            Image(nsImage: Stage.photograph(colorScheme == .dark ? "CourseBoardNight" : "CourseBoardDay"))
                .resizable().interpolation(.high).scaledToFill()
                .frame(width: room.size.width, height: room.size.height, alignment: .bottom)
                .clipped()
        }
        .accessibilityHidden(true)
    }

    /// How much of the foot of a room the sill takes.
    static func foot(in room: CGSize) -> Double { max(room.height, room.width / aspect) * sill }
}

/// What the papers stand on, with its shade on the board.
struct CourseLedge: View {
    @Environment(\.colorScheme) private var colorScheme

    static let height = 16.0
    /// How far from its back edge the papers stand.
    static let standing = 5.0
    private static let shade = 20.0

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: Stage.photograph(colorScheme == .dark ? "CourseLedgeNight" : "CourseLedgeDay"))
                .resizable().interpolation(.high)
                .frame(height: Self.height)
                .clipShape(RoundedRectangle(cornerRadius: 1))
            LinearGradient(colors: [.black.opacity(colorScheme == .dark ? 0.42 : 0.2), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.shade)
                .padding(.horizontal, 3)
        }
        .accessibilityHidden(true)
    }
}

/// What is written smaller on the board. The system's own second colour is too faint on it.
struct BoardNote: ShapeStyle {
    private static let strength = 0.76

    func resolve(in environment: EnvironmentValues) -> Color { House.ink(environment.colorScheme).opacity(Self.strength) }
}

extension View {
    /// Written on the board. The system fills its buttons with the third of these where the window is not in front.
    func onBoard(_ scheme: ColorScheme) -> some View { foregroundStyle(House.ink(scheme), BoardNote(), House.ink(scheme).opacity(0.12)) }
}

/// How large things are on a board of this size.
struct BoardLayout: Equatable {
    /// A narrow board has what is read now over the ledges, not beside them.
    let isStacked: Bool
    /// How high a paper is on a ledge, and the one that is read now.
    let page: Double, open: Double
    /// How many papers a ledge holds, and how wide the place of each is.
    let across: Int, slot: Double
    /// How wide the column of the paper that is read now is.
    let lectern: Double

    static let gap = 44.0
    private static let leastLectern = 290.0, beside = 36.0
    private static let narrow = 760.0, margin = 8.0
    /// The name over a ledge, the ledge, the words under it, and a share of the buttons at the end.
    private static let words = 138.0
    /// The title, the names and the buttons round the paper that is read now.
    private static let around = 310.0
    private static let pages = 104.0...290.0, opens = 150.0...460.0
    /// The height of the paper that is read now, at most, for the board's width.
    private static let stackedOpen = 170.0, openShare = 0.32
    private static let together = 4.0
    /// Between two papers, and the narrowest place that still has room for a title.
    private static let between = 34.0, leastSlot = 132.0

    init(_ board: CGSize) {
        isStacked = board.width < Self.narrow
        let open = isStacked ? Self.stackedOpen : Self.within(Self.opens, min(board.height - Self.around, board.width * Self.openShare))
        let lectern = max(Self.leastLectern, open * FirstPage.aspect + Self.beside)
        let wide = max(isStacked ? board.width : board.width - lectern - Self.gap, 1) - 2 * Self.margin
        // The longest part of a course should stand on one ledge.
        let widest = (wide / Self.together - Self.between) / FirstPage.aspect
        let page = Self.within(Self.pages, min(board.height / Double(Course.Part.lessons.count) - Self.words, widest))
        (self.open, self.lectern, self.page) = (open, lectern, page)
        across = max(Int(wide / max(page * FirstPage.aspect + Self.between, Self.leastSlot)), 2)
        slot = max(wide / Double(across), 1)
    }

    private static func within(_ bounds: ClosedRange<Double>, _ value: Double) -> Double { min(max(value, bounds.lowerBound), bounds.upperBound) }
}
