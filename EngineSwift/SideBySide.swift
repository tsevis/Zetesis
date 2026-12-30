import Foundation

/// Does the work for every item, a few at a time; after a failure starts no other, and throws it.
func sideBySide<Item: Sendable>(_ items: [Item], atOnce: Int, _ work: @escaping @Sendable (Item) throws -> Void) throws {
    let queue = OperationQueue(), failure = Locked<(any Error)?>(nil)
    queue.maxConcurrentOperationCount = atOnce
    for item in items {
        queue.addOperation {
            guard failure.use({ $0 == nil }) else { return }
            autoreleasepool {
                do { try work(item) } catch { failure.use { $0 = $0 ?? error } }
            }
        }
    }
    queue.waitUntilAllOperationsAreFinished()
    if let error = failure.use({ $0 }) { throw error }
}

final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func use<Result>(_ body: (inout Value) -> Result) -> Result { lock.withLock { body(&value) } }
}
