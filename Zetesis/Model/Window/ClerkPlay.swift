import CoreGraphics
import Foundation

/// The shadow play of the shop's assistant, frame by frame, and the way the blind goes with it. She comes behind the
/// blind with the next books, sets them down, greets, and pulls the cord that raises it as she leaves.
/// Scripts/art/clerk/trace.py makes the file and tells how it is written. All times are in seconds from the ring of the bell.
struct ClerkPlay: Sendable {
    /// Outlines on the cloth, in points of the window's glass: all that throws a shadow, and of that what is nearest to
    /// the cloth and so has a clearer edge. Where two of them cross, the light comes through.
    struct Frame: Sendable {
        let whole: [[CGPoint]], near: [[CGPoint]]
    }

    /// When the blind is down, when the play begins, when the cord is pulled, and when the window is open again.
    let down: Double, start: Double, rise: Double, length: Double
    private let rate: Double
    private let frames: [Frame]

    /// Nil when the file is not such a play, or not a whole one.
    init?(_ data: Data) {
        var file = Reader(data)
        guard file.number(UInt32.self) == Self.mark, file.number(UInt16.self) == Self.version, let count = file.number(UInt16.self),
              let rate = file.real(), let down = file.real(), let start = file.real(), let rise = file.real(), let up = file.real(),
              let units = file.number(UInt16.self), units > 0, count > 0, rate > 0, down > 0, start >= 0, rise > down, up > 0
        else { return nil }
        var frames: [Frame] = []
        frames.reserveCapacity(Int(count))
        for _ in 0..<count {
            guard let whole = file.rings(unit: 1 / Double(units)), let near = file.rings(unit: 1 / Double(units)) else { return nil }
            frames.append(Frame(whole: whole, near: near))
        }
        (self.rate, self.down, self.start, self.rise, self.length, self.frames) = (rate, down, start, rise, rise + up, frames)
    }

    /// How far the blind is down: 0 when the window is open, 1 when it is covered.
    func drop(at time: Double) -> Double {
        if time < down { return pow(max(time, 0) / down, 2) }
        let part = min(max((time - rise) / (length - rise), 0), 1)
        return 1 - part * part * part * (10 + part * (6 * part - 15))
    }

    /// What is seen on the cloth; nil before the play begins.
    func frame(at time: Double) -> Frame? {
        guard time >= start else { return nil }
        return frames[min(Int(((time - start) * rate).rounded()), frames.count - 1)]
    }

    /// "CLRK", read as a number.
    private static let mark: UInt32 = 0x4B52_4C43
    private static let version: UInt16 = 1
}

/// Reads numbers one after the other, lowest byte first; nil past the end.
private struct Reader {
    private let bytes: [UInt8]
    private var place = 0

    init(_ data: Data) { bytes = Array(data) }

    mutating func number<Number: FixedWidthInteger>(_: Number.Type) -> Number? {
        let end = place + MemoryLayout<Number>.size
        guard end <= bytes.count else { return nil }
        defer { place = end }
        return bytes[place..<end].reversed().reduce(0) { $0 << 8 | Number(truncatingIfNeeded: $1) }
    }

    mutating func real() -> Double? {
        guard let value = number(UInt32.self).map(Float.init(bitPattern:)), value.isFinite else { return nil }
        return Double(value)
    }

    mutating func rings(unit: Double) -> [[CGPoint]]? {
        guard let count = number(UInt16.self) else { return nil }
        var rings: [[CGPoint]] = []
        for _ in 0..<count {
            guard let length = number(UInt16.self) else { return nil }
            var ring: [CGPoint] = []
            ring.reserveCapacity(Int(length))
            for _ in 0..<length {
                guard let x = number(Int16.self), let y = number(Int16.self) else { return nil }
                ring.append(CGPoint(x: Double(x) * unit, y: Double(y) * unit))
            }
            rings.append(ring)
        }
        return rings
    }
}
