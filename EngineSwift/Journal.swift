import Foundation

/// The log of the updates, which both engines write in the same form; what goes in it is said on standard error too.
struct Journal: Sendable {
    let home: EngineHome

    func note(_ line: String) {
        _ = try? FileHandle.standardError.write(contentsOf: Data((line + "\n").utf8))
        let folder = home.log.parent
        // A log that cannot be written is no reason to stop.
        _ = try? folder.makeFolder()
        _ = try? SafeWrite.append("\(Self.time()) \(line)\n", to: home.log)
    }

    private static func time() -> String {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "yyyy-MM-dd HH:mm:ss,SSS"
        return clock.string(from: Date())
    }
}

/// Seconds since 1970, as the notes beside the books keep them.
func secondsNow() -> Double { Date().timeIntervalSince1970 }
