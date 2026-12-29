import SwiftUI

/// The wall of the library as it is seen from where one stands: the photograph, joined to itself without end, and the
/// books on its shelves. It can be animated: every picture on the way is drawn for its own camera.
struct HallView<Run: View>: View, Animatable {
    var camera: HallCamera
    /// How much of the books stands already, while the library is being put up.
    var filled: Double
    let hall: LibraryHall
    let photograph: HallPhotograph?
    let pictures: BayPictures
    /// The books that another view draws now, on their way to the shelves.
    let away: Set<Int64>
    /// The book under the pointer, a little out of its row.
    let raised: LibraryHall.Place?
    let colour: (Int64) -> RGB?
    /// What lies over the bays of a topic: its name, and what can be done there.
    @ViewBuilder let run: (LibraryHall.Run, CGRect) -> Run
    @Environment(\.displayScale) private var displayScale

    nonisolated var animatableData: AnimatablePair<HallCamera.AnimatableData, Double> {
        get { AnimatablePair(camera.animatableData, filled) }
        set { (camera.animatableData, filled) = (newValue.first, newValue.second) }
    }

    var body: some View {
        GeometryReader { area in
            let size = area.size
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    wall(context, size)
                    for bay in hall.bays where !bay.books.isEmpty { books(of: bay, context, size) }
                    raise(context, size)
                }
                ForEach(hall.runs) { one in
                    let frame = camera.seen(one.frame, in: size)
                    if frame.intersects(CGRect(origin: .zero, size: size)) {
                        run(one, frame).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
                    }
                }
            }
        }
        .clipped()
    }

    private func wall(_ context: GraphicsContext, _ size: CGSize) {
        guard let level = photograph?.level(for: camera.scale * displayScale) else { return }
        let image = context.resolve(Image(decorative: level.image, scale: 1))
        let width = HallPlan.bay * Double(HallPlan.baysInPicture), height = HallPlan.storey
        let first = camera.place(under: .zero, in: size), last = camera.place(under: CGPoint(x: size.width, y: size.height), in: size)
        for row in Int((first.y / height).rounded(.down))...Int((last.y / height).rounded(.down)) {
            for column in Int((first.x / width).rounded(.down))...Int((last.x / width).rounded(.down)) {
                context.draw(image, in: onPixels(CGRect(x: Double(column) * width, y: Double(row) * height, width: width, height: height), size))
            }
        }
    }

    /// Where a part of the wall is seen, from whole pixel to whole pixel: between two pieces no line shows.
    private func onPixels(_ part: CGRect, _ size: CGSize) -> CGRect {
        let seen = camera.seen(part, in: size)
        func whole(_ value: Double) -> Double { (value * displayScale).rounded() / displayScale }
        let (x, y) = (whole(seen.minX), whole(seen.minY))
        return CGRect(x: x, y: y, width: whole(seen.maxX) - x, height: whole(seen.maxY) - y)
    }

    private func books(of bay: LibraryHall.Bay, _ context: GraphicsContext, _ size: CGSize) {
        let shelves = HallPlan.books.offsetBy(dx: bay.frame.minX, dy: bay.frame.minY), rect = onPixels(shelves, size)
        guard rect.intersects(CGRect(origin: .zero, size: size)) else { return }
        guard !bay.books.contains(where: { away.contains($0.id) }) else {
            for place in bay.books where !away.contains(place.id) {
                if let colour = colour(place.id) { BookArt.drawFarSpine(colour, context, in: camera.seen(place.frame, in: size)) }
            }
            return
        }
        guard let picture = pictures.picture(of: bay, .needed(camera.scale * displayScale)) else { return }
        var context = context
        if filled < 1 { context.clip(to: standing(bay, rect)) }
        context.draw(Image(decorative: picture, scale: 1), in: rect)
    }

    /// The part of a bay that is filled already: the bays a little after one another, each from its highest shelf down.
    private func standing(_ bay: LibraryHall.Bay, _ rect: CGRect) -> Path {
        let turn = Double(bay.column + bay.row) / Double(max(hall.columns + hall.rows, 1)), share = 0.55
        let done = min(max((filled - turn * (1 - share)) / share, 0), 1) * Double(HallPlan.shelves), step = rect.height / Double(HallPlan.shelves)
        return Path { path in
            for shelf in 0..<HallPlan.shelves {
                path.addRect(CGRect(x: rect.minX, y: rect.minY + Double(shelf) * step, width: rect.width * min(max(done - Double(shelf), 0), 1), height: step))
            }
        }
    }

    private func raise(_ context: GraphicsContext, _ size: CGSize) {
        guard let raised, let colour = colour(raised.id), !away.contains(raised.id) else { return }
        let stood = camera.seen(raised.frame, in: size), up = max(camera.scale * 1.6, 3)
        context.fill(Path(stood), with: .color(.black.opacity(0.75)))
        // Near enough to be read it keeps its own back; from afar its colour is all there is of it.
        let grain = BayPictures.Grain.needed(camera.scale * displayScale)
        guard grain != .far, let bay = hall.bays.first(where: { $0.frame.contains(CGPoint(x: raised.frame.midX, y: raised.frame.midY)) }),
              let picture = pictures.picture(of: bay, grain) else {
            return BookArt.drawFarSpine(colour, context, in: stood.offsetBy(dx: 0, dy: -up))
        }
        var context = context
        let shelves = camera.seen(HallPlan.books.offsetBy(dx: bay.frame.minX, dy: bay.frame.minY), in: size)
        context.clip(to: Path(stood.offsetBy(dx: 0, dy: -up)))
        context.draw(Image(decorative: picture, scale: 1), in: shelves.offsetBy(dx: 0, dy: -up))
        context.fill(Path(stood.offsetBy(dx: 0, dy: -up)), with: .color(.white.opacity(0.12)))
    }
}

extension HallCamera: Animatable {
    /// How near it is counts by how many times: so it comes near as evenly as it goes far.
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { AnimatablePair(AnimatablePair(middle.x, middle.y), log(scale)) }
        set { self = HallCamera(middle: CGPoint(x: newValue.first.first, y: newValue.first.second), scale: exp(newValue.second)) }
    }
}
