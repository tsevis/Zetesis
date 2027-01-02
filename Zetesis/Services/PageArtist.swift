import Foundation
import os

/// Has pages drawn by `zetesis-draw`, a program of its own beside the app, and ends with what it gave when a page was too much for it.
struct PageArtist: Sendable {
    enum Trouble: Error {
        /// The file is no PDF that can be read, or one of its pages takes too long or brings down who draws it.
        case file
        /// It could not be tried, which says nothing of the file.
        case notTried
    }

    static let standard = PageArtist(program: Bundle.main.url(forAuxiliaryExecutable: "zetesis-draw")?.absoluteURL)
    private static let log = Logger(subsystem: "com.tsevis.zetesis", category: "covers")
    /// How a program ends that a file brought down.
    private static let falls: Set<Int32> = [SIGXCPU, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE]
    private static let mostBytes: UInt64 = 256 * 1024 * 1024

    let program: URL?
    /// What a page may take of the processor. The heaviest maps are drawn well within it.
    var seconds = 20

    func cover(of pdf: URL, side: Int) throws(Trouble) -> FoundCover {
        var found: FoundCover?
        try run("cover", pdf, side, [], .utility) { found = $0.flatMap { try? PropertyListDecoder().decode(FoundCover.self, from: $0) } }
        guard let found else { throw .file }
        return found
    }

    /// Gives each page as it is drawn, nil for one that cannot be. Numbers from 1.
    func pages(_ numbers: [Int], of pdf: URL, side: Int, _ quality: QualityOfService = .utility, each: (DrawnPage?) -> Void) throws(Trouble) {
        guard !numbers.isEmpty else { return }
        try run("pages", pdf, side, numbers, quality) { each($0.flatMap { try? PropertyListDecoder().decode(DrawnPage.self, from: $0) }) }
    }

    private func run(_ job: String, _ pdf: URL, _ side: Int, _ pages: [Int], _ quality: QualityOfService, each: (Data?) -> Void) throws(Trouble) {
        guard let program else { throw .notTried }
        let process = Process(), out = Pipe()
        process.executableURL = program
        process.arguments = [job, pdf.path(percentEncoded: false), "\(side)", "\(seconds)"] + pages.map(String.init)
        process.qualityOfService = quality
        (process.standardInput, process.standardOutput, process.standardError) = (FileHandle.nullDevice, out, FileHandle.nullDevice)
        do { try process.run() } catch {
            Self.log.error("zetesis-draw did not start: \(error.localizedDescription, privacy: .public)")
            throw .notTried
        }
        // A program that does not even begin says nothing of the file. The rest ends when the program does, whatever became of it.
        let hasBegun = Self.next(from: out.fileHandleForReading) != nil
        while !Task.isCancelled, let data = Self.next(from: out.fileHandleForReading) { each(data.isEmpty ? nil : data) }
        if Task.isCancelled { process.terminate() }
        process.waitUntilExit()
        let status = process.terminationStatus
        guard hasBegun else {
            Self.log.error("zetesis-draw did not begin (\(status))")
            throw .notTried
        }
        if process.terminationReason == .exit, status == 0 { return }
        let isOfFile = process.terminationReason == .uncaughtSignal ? Self.falls.contains(status) : status == EX_DATAERR
        if isOfFile { Self.log.notice("a PDF was given up (\(status))") }
        throw isOfFile ? .file : .notTried
    }

    /// Nil at the end.
    private static func next(from file: FileHandle) -> Data? {
        guard let head = read(8, from: file) else { return nil }
        let length = head.reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return length <= mostBytes ? read(Int(length), from: file) : nil
    }

    private static func read(_ count: Int, from file: FileHandle) -> Data? {
        var data = Data()
        while data.count < count {
            guard let more = try? file.read(upToCount: count - data.count), !more.isEmpty else { return nil }
            data += more
        }
        return data
    }
}
