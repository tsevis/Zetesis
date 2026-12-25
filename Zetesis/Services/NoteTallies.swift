import Foundation

/// The tallies of every library, in one file beside the app's other data.
enum NoteTallies {
    private static var file: URL { LibraryLocation.supportFolder.appending(path: "notes.json") }

    static func load(for library: URL) -> NoteTally { all()[id(of: library)] ?? NoteTally() }

    static func save(_ tally: NoteTally, for library: URL) {
        guard let data = try? JSONEncoder().encode(all().merging([id(of: library): tally]) { _, new in new }) else { return }
        try? data.write(to: file, options: .atomic)
    }

    private static func all() -> [String: NoteTally] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: NoteTally].self, from: data)) ?? [:]
    }

    private static func id(of library: URL) -> String { library.standardizedFileURL.path(percentEncoded: false) }
}
