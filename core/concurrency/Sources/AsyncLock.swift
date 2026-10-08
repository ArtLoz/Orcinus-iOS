import Synchronization

/// A lock held across suspension points, which hands itself to waiters in the
/// order they came: kotlinx.coroutines' `Mutex.withLock`, with which the
/// Android version runs requests one after another (the settings tabs, the
/// emboss editor, opening files, profile updates, recent projects).
///
/// An actor does not do this: it lets another call in at every `await`.
public final class AsyncLock: Sendable {
    private struct State {
        var locked = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// Whether a holder has the lock: kotlinx.coroutines' `Mutex.isLocked`.
    public var isLocked: Bool {
        state.withLock { $0.locked }
    }

    public func withLock<Result: Sendable>(_ body: @Sendable () async throws -> Result) async rethrows -> Result {
        await acquire()
        defer { release() }
        return try await body()
    }

    private func acquire() async {
        await withCheckedContinuation { continuation in
            let acquired = state.withLock { state -> Bool in
                if !state.locked {
                    state.locked = true
                    return true
                }
                state.waiters.append(continuation)
                return false
            }
            if acquired {
                continuation.resume()
            }
        }
    }

    private func release() {
        let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
            if state.waiters.isEmpty {
                state.locked = false
                return nil
            }
            // The lock passes to the first waiter without being released.
            return state.waiters.removeFirst()
        }
        next?.resume()
    }
}
