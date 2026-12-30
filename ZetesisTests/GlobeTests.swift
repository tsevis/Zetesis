import CoreGraphics
import Foundation
import Testing
import simd

struct BookCountryTests {
    private func country(_ front: [String], name: String = "Ornament") -> String { BookCountry.of(name: name, front: front, back: []) }

    /// Catches a book filed under the country that only printed it, or that only sells it.
    @Test func thePrinterIsNotThePublisher() {
        #expect(country(["First published in Great Britain in 1998\nCopyright © 1998\nPrinted and bound in China\nDistributed in New York by Abrams"]) == "GB")
        #expect(country(["ISBN 978-3-16-148410-0\nPrinted in Italy, Milano"]) == "DE")
    }

    /// Catches a book on a town filed under the town's country.
    @Test func aTownInTheTitleIsNoPublisher() {
        #expect(country(["ISLAMIC ART IN CAIRO\nCairo\nLONDON"], name: "Islamic Art in Cairo") == "GB")
        #expect(country(["ISLAMIC ART IN CAIRO\nCairo"], name: "Islamic Art in Cairo") == "")
    }

    /// Catches a Swiss book in German taken for a German one, and a group of figures that says nothing taken for a country.
    @Test func theTownChoosesAmongTheCountriesOfTheISBN() {
        #expect(country(["Copyright 1961\nZurich, London, New York\nISBN 3-7212-0145-0"]) == "CH")
        #expect(country(["ISBN 0-306-40615-2"]) == "")
    }

    /// Catches a wrong figure read off a bad scan and taken for an ISBN.
    @Test func aWrongFigureIsNoISBN() {
        #expect(ISBN.full("0-306-40615-2") == "9780306406157")
        #expect(ISBN.full("0-306-40615-3") == nil)
    }
}

struct GlobePilesTests {
    private let spots = (0..<9).map { GlobePlace(degrees: Double($0) * 2, 50) }

    private func volumes(_ ids: Range<Int64>) -> [GlobePiles.Volume] { ids.map { .init(id: $0, width: 15 + Double($0 % 7), height: 24, thickness: 2) } }

    /// Catches books lost, or put down twice, when they are shared out among the piles of a country.
    @Test func everyBookLiesOnce() {
        for count in [1, 2, 3, 8, 81, 401] {
            let piles = GlobePiles(countries: ["GB": volumes(0..<Int64(count))]) { _ in spots }
            #expect(piles.books.map(\.id).sorted() == (0..<Int64(count)).map { $0 })
        }
    }

    /// Catches a book that lies inside another.
    @Test func eachBookLiesOnTheOneBelow() {
        let piles = GlobePiles(countries: ["GB": volumes(0..<100)]) { _ in spots }
        for pile in Dictionary(grouping: piles.books, by: \.place).values {
            let sorted = pile.sorted { $0.base < $1.base }
            #expect(sorted.first?.base == 0)
            for (low, high) in zip(sorted, sorted.dropFirst()) { #expect(abs(low.top - high.base) < 1e-9) }
        }
    }
}

struct GlobePickingTests {
    /// Catches a click on a pile that takes the book under the one that is seen, or one behind the globe.
    @Test func theBookThatIsSeenIsTheOneClicked() throws {
        let size = CGSize(width: 1200, height: 800), here = GlobePlace(degrees: 10, 40)
        let volumes = (0..<12).map { GlobePiles.Volume(id: $0, width: 17, height: 24, thickness: 3) }
        let piles = GlobePiles(countries: ["IT": volumes], shown: [3]) { _ in [here] }
        let top = try #require(piles.books.max { $0.top < $1.top })
        #expect(top.id == 3)
        let camera = GlobeCamera(place: here, near: 0.8), point = try #require(camera.seen(here.up * (1 + top.top), in: size))
        #expect(piles.books.book(at: point, camera: camera, in: size) == 3)
        let behind = GlobeCamera(place: GlobePlace(degrees: -170, -40), near: 0)
        #expect(piles.books.book(at: CGPoint(x: 600, y: 400), camera: behind, in: size) == nil)
    }
}

struct GlobeCameraTests {
    private let size = CGSize(width: 1200, height: 800)

    /// Catches a click that lands beside the country it was meant for, from afar and from near.
    @Test func aPlaceIsFoundWhereItIsSeen() throws {
        for near in [0.0, 0.4, 0.8, 1] {
            let camera = GlobeCamera(place: GlobePlace(degrees: 23.7, 38), near: near), place = GlobePlace(degrees: 25, 39)
            let point = try #require(camera.seen(place.up, in: size)), found = try #require(camera.place(at: point, in: size))
            #expect(simd_distance(found.up, place.up) < 1e-6)
        }
    }

    /// Catches the names of countries on the far side written over the near one, and an eye that sinks into the globe.
    @Test func theFarSideIsHidden() {
        let camera = GlobeCamera(place: GlobePlace(degrees: 0, 40), near: 0)
        #expect(camera.seen(GlobePlace(degrees: 180, -40).up, in: size) == nil)
        for near in stride(from: 0.0, through: 1, by: 0.1) { #expect(simd_length(GlobeCamera(place: camera.place, near: near).eye) > 1.1) }
    }

    /// Catches a way from Alaska to Japan that goes round by Europe.
    @Test func theShorterWayIsTaken() {
        let from = GlobeCamera(place: GlobePlace(degrees: -170, 50)), half = from.going(to: GlobeCamera(place: GlobePlace(degrees: 170, 50)), done: 0.5)
        #expect(abs(abs(half.place.longitude) - .pi) < 1e-6)
    }
}
