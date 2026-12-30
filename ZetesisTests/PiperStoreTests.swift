import Foundation
import Testing

@Suite struct PiperStoreTests {
    @Test("A file is kept only when it is, to the last byte, the one that was asked for")
    func sums() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        let file = PiperVoice.File(name: "voice.onnx", address: url, bytes: 3, sha256: abc)
        try Data("abc".utf8).write(to: url)
        #expect(try PiperStore.isIt(url, file))
        try Data("abd".utf8).write(to: url)
        #expect(try !PiperStore.isIt(url, file))
    }

    @Test("A voice is here only with both its files whole")
    func half() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PiperStore(folder: folder), voice = try #require(PiperVoice.all(for: "el").first)
        let home = store.model(of: voice).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        for file in voice.files {
            #expect(!store.has(voice))
            FileManager.default.createFile(atPath: home.appending(path: file.name).path, contents: nil)
            let handle = try FileHandle(forWritingTo: home.appending(path: file.name))
            try handle.truncate(atOffset: UInt64(file.bytes))
            try handle.close()
        }
        #expect(store.has(voice))
    }

    @Test("Every language of the app has a voice, each in a folder of its own with a plain name")
    func table() {
        for code in ["en", "el", "it", "de", "fr", "es", "pt", "nl", "uk"] { #expect(!PiperVoice.all(for: code).isEmpty) }
        #expect(Set(PiperVoice.all.map(\.folder)).count == PiperVoice.all.count)
        for voice in PiperVoice.all {
            #expect(voice.folder.allSatisfy { $0.isASCII && ($0.isLetter || $0 == "-") })
            #expect(voice.files.count == 2 && voice.files.allSatisfy { $0.address.isSafe(on: PiperVoice.hosts) })
        }
    }
}
