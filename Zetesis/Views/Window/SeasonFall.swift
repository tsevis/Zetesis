import SwiftUI

/// Snow in winter, petals in spring, leaves in autumn, slowly down the street. Summer is still.
struct SeasonFall: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.controlActiveState) private var activeState
    let season: Season

    private struct Look { let count: Int, size: ClosedRange<Double>, speed: Double, colour: Color, isRound: Bool }

    private var look: Look? {
        switch season {
        case .winter: Look(count: 90, size: 1.6...4.6, speed: 0.045, colour: .white, isRound: true)
        case .spring: Look(count: 14, size: 5...9, speed: 0.035, colour: Color(.sRGB, red: 0.95, green: 0.76, blue: 0.8), isRound: false)
        case .summer: nil
        case .autumn: Look(count: 12, size: 7...12, speed: 0.05, colour: Color(.sRGB, red: 0.74, green: 0.29, blue: 0.18), isRound: false)
        }
    }

    var body: some View {
        if let look {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: reducesMotion || activeState == .inactive)) { time in
                Canvas { context, size in draw(look, context, size, at: time.date.timeIntervalSinceReferenceDate) }
            }
        }
    }

    private func draw(_ look: Look, _ context: GraphicsContext, _ size: CGSize, at time: Double) {
        var dice = Dice(state: 77)
        for _ in 0..<look.count {
            let (x, start, depth, phase) = (dice.next(), dice.next(), dice.next(), dice.next() * 6.28)
            let down = (start + time * look.speed * (0.5 + depth)).truncatingRemainder(dividingBy: 1.1) - 0.05
            let side = look.size.lowerBound + (look.size.upperBound - look.size.lowerBound) * depth
            var flake = context
            flake.translateBy(x: (x + sin(time * 0.4 + phase) * 0.015) * size.width, y: down * size.height)
            flake.opacity = 0.35 + depth * 0.5
            if !look.isRound { flake.rotate(by: .radians(time * 0.5 + phase)) }
            flake.fill(Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: look.isRound ? side : side * 0.55)), with: .color(look.colour))
        }
    }
}

/// The same throws for the same start.
struct Dice {
    var state: UInt64

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 33) / Double(UInt64(1) << 31)
    }
}
