import SwiftUI

/// Labels one after the other, going on in the next row where the width ends.
struct LabelFlow: Layout {
    let spacing: Double
    /// Asked for less, it still takes this much.
    var narrowest = 640.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // Asked how small it could be, it would say one label to a row, and the window would grow to hold that.
        let width = max(proposal.width ?? .infinity, narrowest), places = places(subviews, width: width)
        return CGSize(width: width.isFinite ? width : places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, places(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: .unspecified)
        }
    }

    private func places(_ subviews: Subviews, width: Double) -> [CGRect] {
        var x = 0.0, y = 0.0, tallest = 0.0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { (x, y, tallest) = (0, y + tallest + spacing, 0) }
            defer { (x, tallest) = (x + size.width + spacing, max(tallest, size.height)) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
