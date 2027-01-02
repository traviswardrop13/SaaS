import Foundation

/// Waits a limited time for a store answer that may never come. A late answer
/// is dropped; its call is not cancelled, because the SDK owns that work.
public enum FamilyStoreDeadline {
    public static func value<Value: Sendable>(within seconds: Double,
                                              _ operation: @escaping @Sendable () async -> Value) async -> Value? {
        await withCheckedContinuation { continuation in
            let answer = FirstAnswer(continuation)
            Task { answer.finish(await operation()) }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                answer.finish(nil)
            }
        }
    }
}

private final class FirstAnswer<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value?, Never>?
    init(_ continuation: CheckedContinuation<Value?, Never>) { self.continuation = continuation }
    func finish(_ value: Value?) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: value)
    }
}
