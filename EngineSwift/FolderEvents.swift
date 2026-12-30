import CoreServices
import Foundation

/// Tells of changes in the folders of a library, but not of those that the engine makes in them.
final class FolderEvents {
    private static let ignored = FolderWalk.skipped.union([".DS_Store"])
    private static let latency: CFTimeInterval = 1

    private final class Listener: Sendable {
        let roots: [String], apart: String, onChange: @Sendable () -> Void
        init(_ roots: [String], _ apart: String, _ onChange: @escaping @Sendable () -> Void) { (self.roots, self.apart, self.onChange) = (roots, apart, onChange) }

        func concerns(_ path: String) -> Bool {
            if path.hasPrefix(apart) { return false }
            guard let root = roots.first(where: { path.hasPrefix($0 + "/") }) else { return true }
            return !path.dropFirst(root.count).split(separator: "/").contains { FolderEvents.ignored.contains(String($0)) }
        }
    }

    private let stream: FSEventStreamRef

    /// apart: a folder of the engine's own, which may lie inside one of these.
    init?(_ folders: [PosixPath], apart: PosixPath, onChange: @escaping @Sendable () -> Void) {
        let listener = Listener(folders.map(\.text), apart.text + "/", onChange)
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(listener).toOpaque(), retain: { pointer in
            pointer.map { UnsafeRawPointer(Unmanaged<AnyObject>.fromOpaque($0).retain().toOpaque()) }
        }, release: { pointer in pointer.map { Unmanaged<AnyObject>.fromOpaque($0).release() } }, copyDescription: nil)
        let heard: FSEventStreamCallback = { _, info, _, paths, _, _ in
            guard let info, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] else { return }
            let listener = Unmanaged<Listener>.fromOpaque(info).takeUnretainedValue()
            if paths.contains(where: listener.concerns) { listener.onChange() }
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents)
        guard let stream = FSEventStreamCreate(nil, heard, &context, folders.map(\.text) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                                               Self.latency, flags) else { return nil }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .global(qos: .utility))
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
