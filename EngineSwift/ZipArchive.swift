import Foundation
import zlib

/// Reads the entries of a zip, as much of it as an EPUB may use, with the checks of Python's zipfile: a book that one
/// engine calls damaged is damaged for the other too.
final class ZipArchive {
    struct Damaged: LocalizedError {
        let what: String
        var errorDescription: String? { "damaged zip: \(what)" }
    }

    struct Entry {
        let name: String, rawName: [UInt8], method: UInt16, flags: UInt16, checksum: UInt32
        let packedSize: Int, size: Int, offset: Int
        /// Where the next entry begins: what is packed must end before it, or many entries could be the same bytes.
        var end = 0
    }

    private static let maxComment = 1 << 16, chunk = 1 << 16
    private static let endSize = 22, end64Size = 56, locatorSize = 20, headerSize = 46, localSize = 30
    private static let maxVersion: UInt8 = 63
    private static let stored: UInt16 = 0, deflated: UInt16 = 8
    private static let utf8Name: UInt16 = 0x800, unreadable: UInt16 = 0x1 | 0x20 | 0x40  // encrypted, patched

    private let file: Int32, length: Int
    private(set) var entries: [Entry] = []

    init(_ path: PosixPath) throws {
        file = try path.openToRead()
        length = Int(lseek(file, 0, SEEK_END))
        entries = try directory()
    }

    deinit { close(file) }

    /// The last entry of that name, as zipfile has it.
    func entry(named name: String) -> Entry? { entries.last { ExactText($0.name) == ExactText(name) } }

    // MARK: The directory

    private func bytes(at offset: Int, count: Int) throws -> [UInt8] {
        guard offset >= 0, count >= 0, offset <= length, count <= length - offset else { throw Damaged(what: "it ends too soon") }
        var buffer = [UInt8](repeating: 0, count: count), done = 0
        while done < count {
            let read = buffer.withUnsafeMutableBytes { pread(file, $0.baseAddress! + done, count - done, off_t(offset + done)) }
            if read < 0 && errno == EINTR { continue }
            guard read > 0 else { throw FileError(PosixPath("the book"), code: read < 0 ? errno : EIO) }
            done += read
        }
        return buffer
    }

    private struct End { var count: Int, size: Int, offset: Int, at: Int }

    private func directory() throws -> [Entry] {
        let end = try findEnd(), glued = end.at - end.size - end.offset
        guard glued >= 0 else { throw Damaged(what: "its directory is not where it says") }
        let data = try bytes(at: end.offset + glued, count: end.size)
        var found: [Entry] = [], at = 0
        while at < end.size {
            guard at + Self.headerSize <= data.count, data.number(at, 4) == 0x0201_4B50 else { throw Damaged(what: "its directory") }
            let name = data.number(at + 28, 2), extra = data.number(at + 30, 2), comment = data.number(at + 32, 2)
            // Lengths that lead past the end are read as far as there is something, as Python does.
            let nameStart = at + Self.headerSize, nameEnd = min(nameStart + name, data.count), extraEnd = min(nameEnd + extra, data.count)
            found.append(try entry(data, at, name: Array(data[nameStart..<nameEnd]), extra: Array(data[nameEnd..<extraEnd]), glued))
            at = nameStart + name + extra + comment
        }
        return Self.withEnds(found, last: end.offset + glued)
    }

    private static func withEnds(_ entries: [Entry], last: Int) -> [Entry] {
        var entries = entries, end = last
        let order = entries.indices.sorted { (entries[$0].offset, $0) < (entries[$1].offset, $1) }
        for n in order.reversed() {
            entries[n].end = end
            end = entries[n].offset
        }
        return entries
    }

    private func entry(_ data: [UInt8], _ at: Int, name: [UInt8], extra: [UInt8], _ glued: Int) throws -> Entry {
        guard data[at + 6] <= Self.maxVersion else { throw Damaged(what: "it is of version \(data[at + 6])") }
        let flags = UInt16(data.number(at + 8, 2))
        let text = flags & Self.utf8Name != 0 ? String(validating: name, as: UTF8.self) : Decoding.ibmName(name)
        guard let text else { throw Damaged(what: "a name") }
        var sizes = [data.number(at + 24, 4), data.number(at + 20, 4), data.number(at + 42, 4)]
        // Sizes past 32 bits are in a field of their own, only those that did not fit.
        if var field = Self.field(1, in: extra) {
            for n in sizes.indices where sizes[n] == 0xFFFF_FFFF {
                guard field.count >= 8, field[field.startIndex + 7] < 0x80 else { throw Damaged(what: "a size") }
                sizes[n] = Array(field.prefix(8)).number(0, 8)
                field = field.dropFirst(8)
            }
        }
        let (offset, isTooFar) = sizes[2].addingReportingOverflow(glued)
        guard !isTooFar else { throw Damaged(what: "a place") }
        return Entry(name: String(text.unicodeScalars.prefix { $0 != "\0" }), rawName: name, method: UInt16(data.number(at + 10, 2)), flags: flags,
                     checksum: UInt32(data.number(at + 16, 4)), packedSize: sizes[1], size: sizes[0], offset: offset)
    }

    private static func field(_ wanted: Int, in extra: [UInt8]) -> ArraySlice<UInt8>? {
        var at = 0
        while at + 4 <= extra.count {
            let size = extra.number(at + 2, 2), next = at + 4 + size
            guard next <= extra.count else { return nil }
            if extra.number(at, 2) == wanted { return extra[(at + 4)..<next] }
            at = next
        }
        return nil
    }

    private func findEnd() throws -> End {
        guard length >= Self.endSize else { throw Damaged(what: "not a zip") }
        let from = max(0, length - Self.maxComment - Self.endSize), tail = try bytes(at: from, count: length - from)
        let mark = [UInt8]([0x50, 0x4B, 0x05, 0x06])
        // At the very end, or before a comment.
        var at = tail.count - Self.endSize
        if !(tail[at...].starts(with: mark) && tail.number(at + 20, 2) == 0) {
            at = tail.count - 4
            while at >= 0, !tail[at...].starts(with: mark) { at -= 1 }
        }
        guard at >= 0, at + Self.endSize <= tail.count else { throw Damaged(what: "not a zip") }
        let end = End(count: tail.number(at + 10, 2), size: tail.number(at + 12, 4), offset: tail.number(at + 16, 4), at: from + at)
        return try findEnd64(before: end) ?? end
    }

    private func findEnd64(before end: End) throws -> End? {
        let locator = end.at - Self.locatorSize, record = locator - Self.end64Size
        guard record >= 0 else { return nil }
        guard try bytes(at: locator, count: 4).number(0, 4) == 0x0706_4B50 else { return nil }
        let data = try bytes(at: record, count: Self.end64Size)
        guard data.number(0, 4) == 0x0606_4B50 else { return nil }
        guard data[47] < 0x80, data[55] < 0x80, data.number(40, 8) <= length, data.number(48, 8) <= length else { throw Damaged(what: "its end") }
        return End(count: end.count, size: data.number(40, 8), offset: data.number(48, 8), at: record)
    }

    // MARK: An entry

    /// The entry's bytes, limit of them at most, unpacked no further than that whatever size the directory gives.
    func read(_ entry: Entry, limit: Int) throws -> Data {
        guard entry.method == Self.stored || entry.method == Self.deflated else { throw Damaged(what: "\(entry.name) is packed in a way no EPUB may use") }
        guard entry.flags & Self.unreadable == 0 else { throw Damaged(what: "\(entry.name) is encrypted") }
        let local = try bytes(at: entry.offset, count: Self.localSize)
        guard local.number(0, 4) == 0x0403_4B50 else { throw Damaged(what: "the header of \(entry.name)") }
        let name = local.number(26, 2), start = entry.offset + Self.localSize + name + local.number(28, 2)
        guard try bytes(at: entry.offset + Self.localSize, count: name) == entry.rawName else { throw Damaged(what: "\(entry.name) has two names") }
        // Not by a sum: a size near the largest number there is would end the engine.
        guard start <= entry.end, entry.packedSize <= entry.end - start else { throw Damaged(what: "\(entry.name) runs into the next entry") }
        let wanted = min(limit, entry.size)
        let data = entry.method == Self.stored ? try Data(bytes(at: start, count: min(wanted, entry.packedSize))) : try inflate(entry, at: start, wanted)
        // Read to its end, it must be what was packed.
        if wanted == entry.size || data.count < wanted, Self.checksum(data) != entry.checksum { throw Damaged(what: "the checksum of \(entry.name)") }
        return data
    }

    private static func checksum(_ data: Data) -> UInt32 {
        data.withUnsafeBytes { bytes in
            UInt32(truncatingIfNeeded: crc32_z(0, bytes.bindMemory(to: Bytef.self).baseAddress, bytes.count))
        }
    }

    private func inflate(_ entry: Entry, at start: Int, _ wanted: Int) throws -> Data {
        var stream = z_stream(), out = Data(), at = start, left = entry.packedSize, status = Z_OK
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw Damaged(what: "zlib") }
        defer { inflateEnd(&stream) }
        var room = [UInt8](repeating: 0, count: Self.chunk)
        while status != Z_STREAM_END, left > 0, out.count < wanted {
            var packed = try bytes(at: at, count: min(Self.chunk, left))
            at += packed.count
            left -= packed.count
            try packed.withUnsafeMutableBufferPointer { packed in
                stream.next_in = packed.baseAddress
                stream.avail_in = uInt(packed.count)
                repeat {
                    let made = room.withUnsafeMutableBufferPointer { room in
                        stream.next_out = room.baseAddress
                        stream.avail_out = uInt(room.count)
                        status = zlib.inflate(&stream, Z_NO_FLUSH)
                        return room.count - Int(stream.avail_out)
                    }
                    guard [Z_OK, Z_STREAM_END, Z_BUF_ERROR].contains(status) else { throw Damaged(what: entry.name) }
                    out.append(contentsOf: room.prefix(min(made, wanted - out.count)))
                } while status == Z_OK && out.count < wanted && (stream.avail_in > 0 || stream.avail_out == 0)
            }
        }
        return out
    }
}

private extension [UInt8] {
    /// The number that count bytes make from there, the lowest first.
    func number(_ at: Int, _ count: Int) -> Int {
        (0..<count).reversed().reduce(0) { $0 << 8 | Int(self[at + $1]) }
    }
}
