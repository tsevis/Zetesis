import SwiftUI

/// How each tie between books is named and drawn in the sky.
extension Bond {
    var name: String {
        switch self {
        case .meaning: String(localized: "Alike in meaning")
        case .author: String(localized: "Same author")
        case .cites: String(localized: "One cites the other")
        case .sources: String(localized: "Shared sources")
        case .tags: String(localized: "Rare tags in common")
        case .publisher: String(localized: "Same publisher")
        case .copies: String(localized: "Copies and editions")
        }
    }

    var explanation: String {
        switch self {
        case .meaning: String(localized: "A thread from each book to the books that say most nearly the same.")
        case .author: String(localized: "A constellation for each author with two books or more.")
        case .cites: String(localized: "A book names another of your books in its notes; the light runs towards the book cited.")
        case .sources: String(localized: "An arc between books that cite the same works your library does not have.")
        case .tags: String(localized: "A thread through the few books that share a tag.")
        case .publisher: String(localized: "Books of one publisher, as the books that cite them name it.")
        case .copies: String(localized: "Copies and editions of one book circle each other, as double stars do.")
        }
    }

    var colour: Color {
        switch self {
        case .meaning: Color(red: 0.86, green: 0.9, blue: 1)
        case .author: Color(red: 1, green: 0.66, blue: 0.76)
        case .cites: Color(red: 1, green: 0.42, blue: 0.32)
        case .sources: Color(red: 0.35, green: 0.85, blue: 0.85)
        case .tags: Color(red: 0.55, green: 0.9, blue: 0.5)
        case .publisher: Color(red: 0.76, green: 0.6, blue: 1)
        case .copies: Color(red: 0.8, green: 0.92, blue: 1)
        }
    }

    /// How strong its lines are among all the others, and when a star is looked at.
    var faint: Double {
        switch self {
        case .meaning: 0.12
        case .sources, .tags: 0.3
        case .cites: 0.55
        case .author, .publisher, .copies: 0.34
        }
    }

    var stroke: StrokeStyle {
        switch self {
        case .meaning: StrokeStyle(lineWidth: 0.5)
        case .tags: StrokeStyle(lineWidth: 0.8, dash: [2, 3])
        case .publisher: StrokeStyle(lineWidth: 0.9, dash: [7, 3])
        case .sources: StrokeStyle(lineWidth: 0.7)
        case .author, .cites, .copies: StrokeStyle(lineWidth: 0.8, lineCap: .round)
        }
    }

    /// The line of this tie from one point to another.
    func path(from a: CGPoint, to b: CGPoint) -> Path {
        var path = Path()
        switch self {
        case .sources:
            // An arc: these books meet somewhere outside both.
            let (dx, dy) = (b.x - a.x, b.y - a.y)
            path.move(to: a)
            path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2 - dy * 0.18, y: (a.y + b.y) / 2 + dx * 0.18))
        case .copies:
            // An orbit that holds both: long as they are far, and slim.
            let (long, slim) = (hypot(b.x - a.x, b.y - a.y) / 2 + 6, max(6, hypot(b.x - a.x, b.y - a.y) * 0.14))
            let turned = CGAffineTransform(translationX: (a.x + b.x) / 2, y: (a.y + b.y) / 2).rotated(by: atan2(b.y - a.y, b.x - a.x))
            path.addEllipse(in: CGRect(x: -long, y: -slim, width: long * 2, height: slim * 2), transform: turned)
        default:
            path.move(to: a)
            path.addLine(to: b)
        }
        return path
    }

    /// What its line is filled with: a citation fades from the book that cites to the book cited.
    func shading(from a: CGPoint, to b: CGPoint, strength: Double) -> GraphicsContext.Shading {
        guard self == .cites else { return .color(colour.opacity(strength)) }
        return .linearGradient(Gradient(colors: [colour.opacity(strength * 0.08), colour.opacity(strength)]), startPoint: a, endPoint: b)
    }
}

/// A topic's colour in the sky, far from its neighbours' on the wheel.
enum CloudColour {
    static func of(_ cloud: Int) -> Color { colour(cloud, saturation: 0.52) }

    /// For its name: nearly white, with a breath of its colour.
    static func name(_ cloud: Int) -> Color { colour(cloud, saturation: 0.1) }

    private static func colour(_ cloud: Int, saturation: Double) -> Color {
        Color(hue: (Double(cloud) * 0.381_966 + 0.58).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: 1)
    }
}
