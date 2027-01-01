import Foundation
import Testing

struct ChipTests {
    /// Catches voices offered, and downloaded, on a Mac whose processor cannot run what speaks them.
    @Test func aProgramRunsOnlyOnTheProcessorItIsMadeFor() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "zetesis-chip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let forArm = try program(for: CPU_TYPE_ARM64, in: folder), forIntel = try program(for: CPU_TYPE_X86_64, in: folder)
        #expect(Chip.runs(forArm, onAppleSilicon: true))
        #expect(!Chip.runs(forArm, onAppleSilicon: false))
        #expect(Chip.runs(forIntel, onAppleSilicon: false))
        #expect(!Chip.runs(forIntel, onAppleSilicon: true))
        // One for both, and as the Python in the app is named: by a link.
        let link = folder.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: "/usr/bin/true"))
        #expect(Chip.runs(link, onAppleSilicon: true) && Chip.runs(link, onAppleSilicon: false))
        #expect(!Chip.runs(folder.appending(path: "none"), onAppleSilicon: true))
    }

    /// The beginning of a program, which says what it is for.
    private func program(for processor: cpu_type_t, in folder: URL) throws -> URL {
        let file = folder.appending(path: "for-\(processor)")
        let words: [UInt32] = [UInt32(MH_MAGIC_64), UInt32(bitPattern: processor), 0, UInt32(MH_EXECUTE), 0, 0, 0, 0]
        try words.withUnsafeBytes { Data($0) }.write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return file
    }
}
