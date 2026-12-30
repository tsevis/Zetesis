import Testing

struct ShelfZoomTests {
    /// Catches shelves that jump when the hand passes from spines to covers, or when it rests and the books are set out.
    @Test func thePictureGrowsWithoutAJump() {
        let spines = ShelfZoom(value: 0.4)
        #expect(abs(spines.enlargement(at: 0.6) - ShelfZoom(value: 0.6).scale / spines.scale) < 1e-9)
        for start in [0.05, 0.4, 0.95] {
            let sizes = (0...100).map { ShelfZoom(value: start).enlargement(at: Double($0) / 100) }
            #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 < $1 && $1 < $0 * 1.05 })
        }
    }
}
