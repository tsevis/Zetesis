import SwiftUI

/// A topic's name on its shelf: a card in a thin frame of steel that stands before the topic's first book.
enum NamePlate {
    static let height = 34.0
    private static let rim = 1.0, corner = 3.0

    static func draw(in context: GraphicsContext, over rect: CGRect) {
        let ends = (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY))
        context.fill(Path(roundedRect: rect, cornerRadius: corner),
                     with: .linearGradient(Gradient(colors: House.steel), startPoint: ends.0, endPoint: ends.1))
        let card = rect.insetBy(dx: rim, dy: rim)
        context.fill(Path(roundedRect: card, cornerRadius: corner - 1),
                     with: .linearGradient(Gradient(colors: Paper.sheet), startPoint: ends.0, endPoint: ends.1))
        // The frame stands a hair before the card.
        context.stroke(Path(roundedRect: card, cornerRadius: corner - 1), with: .color(.black.opacity(0.12)), lineWidth: 0.5)
    }
}
