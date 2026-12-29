import SwiftUI
import simd

/// Draws what is over the photographed night (SkyBackdrop): a cloud of light for each topic, the lines that tie books, and the stars.
struct SkyPainter {
    let sky: Sky
    let camera: SkyCamera
    let shown: Set<Bond>
    let showsClouds: Bool
    /// The star looked at: the one under the pointer, or else the chosen one.
    let focus: Int?
    let chosen: Int?
    /// While searching, the books that were found; the others fade.
    let found: Set<Int64>?
    /// The covers at hand, by star.
    let pictures: [Int: CGImage]
    let title: (Int64) -> String

    /// The sky as this view shows it, worked out once for a drawing.
    private struct Scene {
        let view: CGRect
        let seen: [SkyCamera.Seen]
        let points: [CGPoint]
        /// The stars in or near the view, the farthest first: what is nearer is drawn over them.
        let inView: [Int]
        /// How tall a cover in the middle of the view is, and how far covers have taken the stars' place.
        let cover: CGFloat
        let covers: Double
    }

    static let space = Color(red: 0.022, green: 0.024, blue: 0.03)
    private static let card = Color(red: 0.13, green: 0.135, blue: 0.15)
    /// A cover this tall has room for its book's title, where it has no picture.
    private static let roomForTitle: CGFloat = 44
    private static let longestTitle = 42
    /// The air round a topic's name.
    private static let air = CGSize(width: 10, height: 3)
    /// Titles are written beside the stars once so few are in view.
    private static let fewEnoughToName = 70
    private static let mostNamedTies = 16
    /// A star this large, in points, is drawn as a marble; a smaller one is a point of light.
    private static let marble: CGFloat = 3
    /// The strengths a halo comes in.
    private static let steps = 10.0
    private static let halo: [(CGFloat, Double)] = [(3.4, 0.07), (2.1, 0.16)]

    func draw(_ context: inout GraphicsContext, size: CGSize) {
        let view = CGRect(origin: .zero, size: size)
        let seen = sky.stars.map { camera.place($0.at, depth: $0.deep, in: size) }
        let points = seen.map(\.point)
        let cover = SkyCovers.height(for: camera, in: size, among: sky.stars.count)
        let near = view.insetBy(dx: -max(60, cover), dy: -max(60, cover))
        let inView = points.indices.filter { near.contains(points[$0]) }.sorted { (seen[$0].near, $0) < (seen[$1].near, $1) }
        let scene = Scene(view: view, seen: seen, points: points, inView: inView, cover: cover, covers: SkyCovers.showing(cover))
        if showsClouds { drawClouds(&context, scene) }
        for bond in Bond.allCases where shown.contains(bond) {
            drawLines(&context, sky.lines[bond] ?? [], of: bond, points, view, strength: bond.faint * (focus == nil ? 1 : 0.3))
        }
        if let focus { drawTies(of: focus, &context, points, view) }
        drawStars(&context, scene)
        if showsClouds && scene.covers < 1 { nameClouds(&context, size, light: 1 - scene.covers) }
        nameStars(&context, scene)
    }

    // MARK: - Clouds

    /// Each star lights the dust round it in its topic's colour; together they are the topic's cloud.
    private func drawClouds(_ context: inout GraphicsContext, _ scene: Scene) {
        let wide = min(max(CGFloat(camera.unit(in: scene.view.size)) * 0.034, 11), 34)
        // Many stars together deepen their colour and do not burn to white, which would hide them.
        var soft = context
        soft.opacity = 0.62
        soft.drawLayer { layer in
            layer.addFilter(.blur(radius: wide * 0.75))
            for star in scene.inView {
                let colour = CloudColour.of(sky.stars[star].cloud).opacity(0.075 * light(of: star) * air(of: star, scene))
                layer.fill(disc(at: scene.points[star], wide * scene.seen[star].scale), with: .color(colour))
            }
        }
    }

    private func nameClouds(_ context: inout GraphicsContext, _ size: CGSize, light: Double) {
        var named = context
        named.opacity = light
        named.addFilter(.shadow(color: Self.space.opacity(0.95), radius: 5))
        // The largest topics first: a name that would lie over one already written is left out.
        var taken: [CGRect] = []
        for n in sky.clouds.indices.sorted(by: { (sky.clouds[$1].count, $0) < (sky.clouds[$0].count, $1) }) {
            let cloud = sky.clouds[n]
            guard cloud.count > 0 else { continue }
            let middle = camera.place(cloud.at, depth: cloud.deep, in: size).point
            let name = context.resolve(Text(Topic.displayName(cloud.name)).font(.system(size: 14.5, weight: .semibold, design: .serif))
                .foregroundStyle(CloudColour.name(n).opacity(focus == nil ? 0.96 : 0.5)))
            let wide = name.measure(in: size)
            let box = CGRect(x: middle.x - wide.width / 2, y: middle.y - wide.height / 2, width: wide.width, height: wide.height)
                .insetBy(dx: -Self.air.width, dy: -Self.air.height)
            guard !taken.contains(where: box.intersects) else { continue }
            taken.append(box)
            // Twice, for its shade: over a crowd of stars one is too thin to read it by.
            named.draw(name, at: middle)
            named.draw(name, at: middle)
        }
    }

    // MARK: - Lines

    private func drawLines(_ context: inout GraphicsContext, _ lines: [Sky.Line], of bond: Bond, _ points: [CGPoint],
                           _ view: CGRect, strength: Double) {
        let seen = lines.filter { isSeen(points[$0.a], points[$0.b], in: view) }
        if bond == .cites {
            // Each has its own fading, from the book that cites to the book cited.
            for line in seen { draw(line, of: bond, &context, points, strength: strength * light(of: line), width: 1) }
            return
        }
        var all = Path()
        for line in seen where light(of: line) == 1 { all.addPath(bond.path(from: points[line.a], to: points[line.b])) }
        context.stroke(all, with: .color(bond.colour.opacity(strength)), style: bond.stroke)
    }

    /// Everything that ties the star looked at, whichever ties are shown, each in its own colour.
    private func drawTies(of star: Int, _ context: inout GraphicsContext, _ points: [CGPoint], _ view: CGRect) {
        for touch in sky.touching[star] {
            guard let line = sky.line(touch) else { continue }
            draw(line, of: touch.bond, &context, points, strength: touch.bond == .meaning ? 0.55 : 0.95, width: 1.5)
        }
    }

    private func draw(_ line: Sky.Line, of bond: Bond, _ context: inout GraphicsContext, _ points: [CGPoint],
                      strength: Double, width: CGFloat) {
        let (a, b) = (points[line.a], points[line.b])
        var style = bond.stroke
        style.lineWidth = max(style.lineWidth, width)
        context.stroke(bond.path(from: a, to: b), with: bond.shading(from: a, to: b, strength: strength), style: style)
    }

    /// Not both ends off the same side of the view.
    private func isSeen(_ a: CGPoint, _ b: CGPoint, in view: CGRect) -> Bool {
        !(max(a.x, b.x) < view.minX || min(a.x, b.x) > view.maxX || max(a.y, b.y) < view.minY || min(a.y, b.y) > view.maxY)
    }

    // MARK: - Stars

    private func radius(of star: Int, _ scene: Scene) -> CGFloat {
        CGFloat((1.1 + sky.stars[star].size * 2.3) * pow(camera.zoom, 0.45)) * scene.seen[star].scale
    }

    /// 1, or less for a book the search did not find.
    private func light(of star: Int) -> Double { found.map { $0.contains(sky.stars[star].book) ? 1 : 0.16 } ?? 1 }

    private func light(of line: Sky.Line) -> Double { min(light(of: line.a), light(of: line.b)) }

    /// 1, or less for what stands far off in a leaning sky.
    private func air(of star: Int, _ scene: Scene) -> Double { min(1, pow(Double(scene.seen[star].scale), 1.6)) }

    private func drawStars(_ context: inout GraphicsContext, _ scene: Scene) {
        let tied = focus.map { star in Set(sky.touching[star].compactMap { sky.other(end: $0, from: star) }) } ?? []
        let light = { (n: Int) in
            light(of: n) * (focus == nil || n == focus || tied.contains(n) ? 1 : 0.45) * air(of: n, scene)
        }
        if scene.covers < 1 { drawHalos(&context, scene, light: light) }
        for n in scene.inView {
            let light = light(n)
            if scene.covers < 1 { drawStar(n, &context, scene, light: light * (1 - scene.covers)) }
            if scene.covers > 0 { drawCover(of: n, &context, scene, light: light * scene.covers) }
        }
        for (star, ring) in [(chosen, 6.0), (focus, 4.0)] {
            guard let star, scene.points.indices.contains(star) else { continue }
            let round = scene.covers > 0.5 ? Path(roundedRect: box(of: star, scene).insetBy(dx: -ring / 2, dy: -ring / 2), cornerRadius: 3)
                : disc(at: scene.points[star], radius(of: star, scene) + ring)
            context.stroke(round, with: .color(.white.opacity(0.9)), lineWidth: 1.2)
        }
    }

    /// The light round the stars, as the eye sees it: those of one topic that shine alike are filled at once.
    private func drawHalos(_ context: inout GraphicsContext, _ scene: Scene, light: (Int) -> Double) {
        let alike = Dictionary(grouping: scene.inView) { n in
            Glow(cloud: sky.stars[n].cloud, step: Int((light(n) * Self.steps).rounded()))
        }
        for (glow, stars) in alike where glow.step > 0 {
            let colour = CloudColour.of(glow.cloud).opacity(Double(glow.step) / Self.steps * (1 - scene.covers))
            for (reach, faint) in Self.halo {
                let discs = Path { path in
                    for n in stars { path.addPath(disc(at: scene.points[n], radius(of: n, scene) * reach)) }
                }
                context.fill(discs, with: .color(colour.opacity(faint)))
            }
        }
    }

    private struct Glow: Hashable {
        let cloud: Int, step: Int
    }

    private func drawStar(_ n: Int, _ context: inout GraphicsContext, _ scene: Scene, light: Double) {
        let star = sky.stars[n], point = scene.points[n], radius = radius(of: n, scene)
        if star.fame > 0 { drawRays(&context, at: point, radius: radius, fame: star.fame, light: light) }
        let colour = CloudColour.of(star.cloud).opacity(light)
        if radius < Self.marble {
            context.fill(disc(at: point, radius), with: .color(colour))
            context.fill(disc(at: point, radius * 0.5), with: .color(.white.opacity(0.9 * light)))
        } else {
            // A glass marble: lit from above left, darker towards its edge.
            context.fill(disc(at: point, radius), with: .color(colour))
            let lamp = CGPoint(x: point.x - radius * 0.35, y: point.y - radius * 0.4)
            context.fill(disc(at: point, radius), with: .radialGradient(
                Gradient(stops: [.init(color: .white.opacity(0.9 * light), location: 0), .init(color: .white.opacity(0), location: 0.4),
                                 .init(color: .black.opacity(0.45 * light), location: 1)]),
                center: lamp, startRadius: 0, endRadius: radius * 1.5))
        }
        if found != nil && self.light(of: n) == 1 {
            context.stroke(disc(at: point, radius + 3), with: .color(.white.opacity(0.55 * light)), lineWidth: 0.8)
        }
    }

    /// A book the library's other books cite shines: four rays, longer the more that cite it.
    private func drawRays(_ context: inout GraphicsContext, at point: CGPoint, radius: CGFloat, fame: Int, light: Double) {
        let reach = radius * (1.8 + log2(CGFloat(fame) + 1) * 0.9)
        var rays = Path()
        rays.move(to: CGPoint(x: point.x - reach, y: point.y))
        rays.addLine(to: CGPoint(x: point.x + reach, y: point.y))
        rays.move(to: CGPoint(x: point.x, y: point.y - reach))
        rays.addLine(to: CGPoint(x: point.x, y: point.y + reach))
        context.stroke(rays, with: .color(.white.opacity(0.55 * light)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
    }

    private func disc(at point: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: - Covers

    /// Where a star's cover is drawn: as tall as covers are there, and as wide as its picture asks.
    private func box(of star: Int, _ scene: Scene) -> CGRect {
        let tall = scene.cover * scene.seen[star].scale
        let shape = pictures[star].map { CGFloat($0.width) / CGFloat(max($0.height, 1)) } ?? SkyCovers.shape
        let wide = tall * min(shape, 1.5), point = scene.points[star]
        return CGRect(x: point.x - wide / 2, y: point.y - tall / 2, width: wide, height: tall)
    }

    /// The book's cover in its topic's colour: its picture, or a card with its title until there is one.
    private func drawCover(of n: Int, _ context: inout GraphicsContext, _ scene: Scene, light: Double) {
        let star = sky.stars[n], box = box(of: n, scene), colour = CloudColour.of(star.cloud)
        let edge = Path(roundedRect: box, cornerRadius: max(1, box.height * 0.02))
        var cover = context
        cover.opacity = light
        cover.fill(Path(roundedRect: box.offsetBy(dx: 1.5, dy: 2), cornerRadius: 2), with: .color(.black.opacity(0.45)))
        if let picture = pictures[n] {
            cover.draw(Image(decorative: picture, scale: 1), in: box)
        } else {
            cover.fill(edge, with: .color(Self.card))
            cover.fill(edge, with: .color(colour.opacity(0.3)))
            if box.height >= Self.roomForTitle {
                let name = Text(title(star.book)).font(.system(size: min(max(box.height * 0.085, 6), 13), weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                cover.draw(name, in: box.insetBy(dx: box.height * 0.07, dy: box.height * 0.08))
            }
        }
        cover.stroke(edge, with: .color(colour.opacity(0.85)), lineWidth: max(0.6, box.height * 0.012))
        if star.fame > 0 {
            drawRays(&context, at: CGPoint(x: box.maxX, y: box.minY), radius: max(2.5, box.height * 0.035), fame: star.fame, light: light)
        }
    }

    // MARK: - Names

    /// The star looked at and the stars tied to it, by title; and every star, once few are in view and
    /// their covers do not yet say which they are.
    private func nameStars(_ context: inout GraphicsContext, _ scene: Scene) {
        var named = context
        named.addFilter(.shadow(color: .black, radius: 2.5))
        var written = Set<Int>()
        func write(_ star: Int, strong: Bool) {
            guard written.insert(star).inserted, scene.points.indices.contains(star) else { return }
            let name = Text(String(title(sky.stars[star].book).prefix(Self.longestTitle)))
                .font(.system(size: strong ? 12 : 10, weight: strong ? .semibold : .regular))
                .foregroundStyle(.white.opacity(strong ? 1 : 0.8))
            let aside = scene.covers > 0.5 ? box(of: star, scene).width / 2 : radius(of: star, scene)
            named.draw(name, at: CGPoint(x: scene.points[star].x + aside + 7, y: scene.points[star].y), anchor: .leading)
        }
        if let focus {
            write(focus, strong: true)
            let tied = sky.touching[focus].filter { $0.bond != .meaning } + sky.touching[focus].filter { $0.bond == .meaning }
            for touch in tied.prefix(Self.mostNamedTies) { sky.other(end: touch, from: focus).map { write($0, strong: false) } }
        }
        if let chosen { write(chosen, strong: true) }
        guard scene.inView.count <= Self.fewEnoughToName, scene.covers < 1 else { return }
        for star in scene.inView where light(of: star) == 1 { write(star, strong: false) }
    }
}
