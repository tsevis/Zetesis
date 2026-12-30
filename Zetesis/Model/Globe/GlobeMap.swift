import CoreGraphics
import Foundation
import ImageIO

/// Where the countries are on the globe: made with its pictures by Scripts/art/globe/globe.py.
struct GlobeMap: Sendable {
    private struct File: Decodable {
        let codes: [String]
        /// Longitude and latitude in degrees, the middle of the country first.
        let spots: [String: [[Double]]]
    }

    private let codes: [String]
    private let places: [String: [GlobePlace]]
    /// The map again, small: each point has the number of its country, 0 for the sea.
    private let keys: [UInt8]
    private let width: Int, height: Int

    static let empty = GlobeMap()
    var isReady: Bool { width > 0 }

    /// Read from the app's own files; empty when they are not there.
    init(countries: URL, keys: URL) {
        guard let data = try? Data(contentsOf: countries), let source = CGImageSourceCreateWithURL(keys as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let map = try? GlobeMap(countries: data, keys: image) else { self = .empty; return }
        self = map
    }

    private init() { (codes, places, keys, width, height) = ([], [:], [], 0, 0) }

    init(countries: Data, keys image: CGImage) throws {
        let file = try JSONDecoder().decode(File.self, from: countries)
        codes = file.codes
        places = file.spots.mapValues { $0.filter { $0.count == 2 }.map { GlobePlace(degrees: $0[0], $0[1]) } }
        (width, height) = (image.width, image.height)
        // The numbers as they are in the picture: drawing it would change them by its colour space.
        guard image.bitsPerPixel == 8, let data = image.dataProvider?.data as Data? else { throw CocoaError(.fileReadCorruptFile) }
        let row = image.bytesPerRow, broad = width
        keys = (0..<height).flatMap { data[data.startIndex + $0 * row..<data.startIndex + $0 * row + broad] }
    }

    func spots(of country: String) -> [GlobePlace] { places[country] ?? [] }

    func country(at place: GlobePlace) -> String? {
        guard width > 0 else { return nil }
        let x = Int((place.longitude / (2 * .pi) + 0.5) * Double(width)), y = Int((0.5 - place.latitude / .pi) * Double(height))
        let key = Int(keys[min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)])
        return key > 0 && key <= codes.count ? codes[key - 1] : nil
    }
}
