import Testing

/// Books without a picture, whose cloth was kept on the disk by an earlier version.
struct ClothTests {
    @Test("A cloth kept in an old colour is dyed again in the house's, and keeps its shape and title")
    func dyedAgain() {
        let ochre = RGB(r: 0.50, g: 0.38, b: 0.18)
        let old = CoverTraits(kind: .missing, aspect: 0.8, height: 21, mean: ochre, spine: ochre, label: "Lace")
        let dyed = old.dyed(seed: 7)
        #expect(dyed.spine == CoverTraits.cloth(seed: 7).spine)
        #expect(dyed.mean == dyed.spine)
        #expect(dyed.aspect == 0.8 && dyed.height == 21 && dyed.label == "Lace")
    }

    @Test("A photographed cover keeps its own colours")
    func pictureStays() {
        let ochre = RGB(r: 0.50, g: 0.38, b: 0.18)
        let cover = CoverTraits(kind: .cover, aspect: 0.8, height: 21, mean: ochre, spine: ochre, label: nil)
        #expect(cover.dyed(seed: 7) == cover)
    }
}
