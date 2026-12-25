import SwiftUI

/// The slip of yellow paper that tells, on the shelves, that a book has notes in it.
enum NoteFlag {
    private static let paper = Color(.sRGB, red: 1, green: 0.90, blue: 0.32)
    private static let fold = Color(.sRGB, red: 0.86, green: 0.72, blue: 0.16)
    private static let lean = Angle.degrees(7)

    /// On a cover: a note stuck over its right edge, a little askew, one corner curling up. Below the
    /// top corner, where a search puts the number of matching pages.
    static func drawNote(_ context: GraphicsContext, on cover: CGRect) {
        let side = min(max(cover.width * 0.28, 11), 20)
        let note = CGRect(x: cover.maxX - side * 0.72, y: cover.minY + cover.height * 0.2, width: side, height: side)
        var context = context
        context.translateBy(x: note.midX, y: note.midY)
        context.rotate(by: lean)
        context.translateBy(x: -note.midX, y: -note.midY)
        let curl = side * 0.3
        var sheet = Path()
        sheet.move(to: CGPoint(x: note.minX, y: note.minY))
        sheet.addLine(to: CGPoint(x: note.maxX, y: note.minY))
        sheet.addLine(to: CGPoint(x: note.maxX, y: note.maxY - curl))
        sheet.addLine(to: CGPoint(x: note.maxX - curl, y: note.maxY))
        sheet.addLine(to: CGPoint(x: note.minX, y: note.maxY))
        sheet.closeSubpath()
        var shadowed = context
        shadowed.addFilter(.shadow(color: .black.opacity(0.4), radius: 2, x: 0, y: 1.2))
        shadowed.fill(sheet, with: .color(paper))
        var corner = Path()
        corner.move(to: CGPoint(x: note.maxX, y: note.maxY - curl))
        corner.addLine(to: CGPoint(x: note.maxX - curl, y: note.maxY - curl))
        corner.addLine(to: CGPoint(x: note.maxX - curl, y: note.maxY))
        corner.closeSubpath()
        context.fill(corner, with: .color(fold))
        guard side >= 14 else { return }
        // Two strokes of a pen: it is written on.
        for row in [0.34, 0.54] {
            let y = note.minY + side * row
            context.stroke(Path { $0.move(to: CGPoint(x: note.minX + side * 0.2, y: y)); $0.addLine(to: CGPoint(x: note.maxX - side * 0.24, y: y)) },
                           with: .color(.black.opacity(0.35)), lineWidth: 1)
        }
    }

    /// On a spine: the end of a slip standing out from between the pages.
    static func drawTab(_ context: GraphicsContext, on spine: CGRect) {
        let width = min(max(spine.width * 0.5, 4), 8)
        let tab = CGRect(x: spine.midX - width / 2, y: spine.minY - 6, width: width, height: 8)
        var shadowed = context
        shadowed.addFilter(.shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 0.5))
        shadowed.fill(Path(roundedRect: tab, cornerRadius: 1), with: .color(paper))
    }

    /// On a tile of the wall: a yellow corner.
    static func drawCorner(_ context: GraphicsContext, on tile: CGRect) {
        let side = min(max(tile.width * 0.3, 5), 10)
        var corner = Path()
        corner.move(to: CGPoint(x: tile.maxX - side, y: tile.minY))
        corner.addLine(to: CGPoint(x: tile.maxX, y: tile.minY))
        corner.addLine(to: CGPoint(x: tile.maxX, y: tile.minY + side))
        corner.closeSubpath()
        context.fill(corner, with: .color(paper))
    }
}
