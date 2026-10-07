import Synchronization

/// Work that outlives the screen that started it: the Android version's
/// application `CoroutineScope`, where use cases launch long operations (a
/// slice continues when its screen is left). It keeps every task it launched
/// until the task ends, so tests can wait for the work to settle (`idle()`), as
/// the Android tests run it at once on `Dispatchers.Unconfined`.
public final class AppScope: Sendable {
    private struct State {
        var tasks: [Int: Task<Void, Never>] = [:]
        var nextTask = 0
        var idleWaiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// Starts `operation` in the scope: `scope.launch { }`.
    @discardableResult
    public func launch(_ operation: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        state.withLock { state in
            let id = state.nextTask
            state.nextTask += 1
            let task = Task {
                await operation()
                self.finished(id)
            }
            state.tasks[id] = task
            return task
        }
    }

    /// Cancels every task of the scope.
    public func cancelAll() {
        let tasks = state.withLock { Array($0.tasks.values) }
        for task in tasks {
            task.cancel()
        }
    }

    /// Returns once no task of the scope runs, including the tasks they launch meanwhile.
    public func idle() async {
        await withCheckedContinuation { continuation in
            let resume = state.withLock { state -> Bool in
                if state.tasks.isEmpty {
                    return true
                }
                state.idleWaiters.append(continuation)
                return false
            }
            if resume {
                continuation.resume()
            }
        }
    }

    private func finished(_ id: Int) {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.tasks.removeValue(forKey: id)
            guard state.tasks.isEmpty else { return [] }
            defer { state.idleWaiters.removeAll() }
            return state.idleWaiters
        }
        for waiter in waiters {
            waiter.resume()
        }
    }
}
