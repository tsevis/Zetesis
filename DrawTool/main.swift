import Darwin
import Foundation
import PDFKit

// zetesis-draw cover <file.pdf> <side> <seconds>            the page that looks like a cover (FoundCover)
// zetesis-draw pages <file.pdf> <side> <seconds> <page>...  each of these pages (DrawnPage), or its first one where it has no such page
//
// Draws for the app, which takes no harm when a page takes for ever or brings down who draws it. Every answer is a property
// list after its length; an empty one stands for a page that cannot be drawn, and one comes before all others, to say that the
// program runs. A page that takes more than `seconds` of the processor ends the program. Waiting for a slow disk does not count
// there; that ends it only after `longestWait`.

private let longestWait: UInt32 = 120

private func answer(_ value: (any Encodable)?) throws {
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let data = try value.map { try encoder.encode($0) } ?? Data()
    try FileHandle.standardOutput.write(contentsOf: withUnsafeBytes(of: UInt64(data.count).littleEndian) { Data($0) } + data)
}

/// From now on, so much more of the processor may be used, and so long be waited.
private func allow(_ seconds: Int) {
    var used = rusage(), limit = rlimit()
    getrusage(RUSAGE_SELF, &used)
    getrlimit(RLIMIT_CPU, &limit)
    limit.rlim_cur = min(rlim_t(used.ru_utime.tv_sec + used.ru_stime.tv_sec + seconds + 1), limit.rlim_max)
    guard setrlimit(RLIMIT_CPU, &limit) == 0 else { exit(EX_OSERR) }
    alarm(longestWait)
}

private let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 4, ["cover", "pages"].contains(arguments[0]), let side = Int(arguments[2]), (1...4096).contains(side),
      let seconds = Int(arguments[3]), seconds > 0 else {
    FileHandle.standardError.write(Data("usage: zetesis-draw cover|pages <file.pdf> <side> <seconds> [page ...]\n".utf8))
    exit(EX_USAGE)
}
try answer(nil)
allow(seconds)
private let file = URL(filePath: arguments[1])
// One that cannot be read now, for its disk went away or it is not ours to read, is not at fault.
guard let handle = try? FileHandle(forReadingFrom: file), (try? handle.read(upToCount: 1)) != nil else { exit(EX_NOINPUT) }
try? handle.close()
guard let document = PDFDocument(url: file), !document.isLocked else { exit(EX_DATAERR) }
if arguments[0] == "cover" {
    try answer(PageDrawing.cover(of: document, side: side) { allow(seconds) })
} else {
    for number in arguments.dropFirst(4).compactMap({ Int($0) }) {
        allow(seconds)
        try autoreleasepool { try answer((document.page(at: number - 1) ?? document.page(at: 0)).flatMap { PageDrawing.draw($0, side: side) }) }
    }
}
