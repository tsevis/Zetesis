import CoreGraphics
import Foundation
import Testing

/// The shadow play of the shop's assistant, as Scripts/art/clerk/trace.py recorded it for the app.
@Suite struct ClerkPlayTests {
    private static let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Zetesis/Resources/WindowClerk.shadow")

    /// The shadow is only on the cloth: once the blind opens, someone still behind it would vanish into the air.
    @Test func sheIsGoneBeforeTheBlindShowsTheShop() throws {
        let play = try #require(ClerkPlay(try Data(contentsOf: Self.file)))
        // The side she leaves by, over the ledge; the cord ends higher than this.
        let way = CGRect(x: 920, y: 400, width: 542, height: 158)
        var opened = 0
        for tick in 0...Int(play.length * 60) {
            let time = Double(tick) / 60, edge = WindowPlace.glass.height * play.drop(at: time)
            guard time > play.rise, edge < way.maxY else { continue }
            opened += 1
            let seen = play.frame(at: time).map { $0.whole.joined().filter { way.contains($0) && $0.y > edge } } ?? []
            #expect(seen.isEmpty, "At \(time) s she is seen under an open blind")
        }
        #expect(opened > 10)
    }

    @Test func theBlindIsDownForAsLongAsTheBooksMayChange() throws {
        let play = try #require(ClerkPlay(try Data(contentsOf: Self.file)))
        #expect(play.drop(at: 0) == 0)
        #expect(play.drop(at: play.length) == 0)
        for time in stride(from: play.down, through: play.rise, by: 1 / 60) { #expect(play.drop(at: time) == 1) }
    }

    @Test func aFileThatIsCutShortIsNoPlay() throws {
        let data = try Data(contentsOf: Self.file)
        for length in [0, 3, 20, 31, 2_000, data.count - 1] { #expect(ClerkPlay(data.prefix(length)) == nil) }
    }
}
