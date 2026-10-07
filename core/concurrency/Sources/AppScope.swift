import Synchronization

/// Work that outlives the screen that started it: the Android version's
/// application `CoroutineScope`, where use cases launch long operations (a
/// slice continues when its screen is left). It keeps every task it launched
/// until the task ends, so tests can wait for the work to settle (`idle()`), as
/// the Android tests run it at once on `Dispatchers.Unconfined`.
public final class AppScope: Sendable {
    private struct State {
        /// The tasks that have not ended, by the number `launch` gave them.
        var running: Set<Int> = []
        var tasks: [Int: Task<Void, Never>] = [:]
        var nextTask = 0
        var idleWaiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())
    private let immediate: Bool

    /// `immediate` starts launched work at once on the caller's thread, until it
    /// first waits, as the Android tests' `CoroutineScope(Dispatchers.Unconfined)`
    /// runs it: with fakes that never wait, the work is done when `launch`
    /// returns. The app's own scope is not immediate, as the Android version's
    /// runs on `Dispatchers.Default`. Before iOS 26 and macOS 26, which start a
    /// task synchronously (`Task.immediate`), the work starts as any task does.
    public init(immediate: Bool = false) {
        self.immediate = immediate
    }

    /// Starts `operation` in the scope: `scope.launch { }`.
    @discardableResult
    public func launch(_ operation: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        let id = state.withLock { state in
            defer { state.nextTask += 1 }
            state.running.insert(state.nextTask)
            return state.nextTask
        }
        let body: @Sendable () async -> Void = {
            await operation()
            self.finished(id)
        }
        let task: Task<Void, Never>
        if immediate, #available(macOS 26, iOS 26, *) {
            task = Task.immediate(operation: body)
        } else {
            task = Task(operation: body)
        }
        // An immediate task may have ended already.
        state.withLock { state in
            if state.running.contains(id) {
                state.tasks[id] = task
            }
        }
        return task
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
                if state.running.isEmpty {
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
            state.running.remove(id)
            state.tasks.removeValue(forKey: id)
            guard state.running.isEmpty else { return [] }
            defer { state.idleWaiters.removeAll() }
            return state.idleWaiters
        }
        for waiter in waiters {
            waiter.resume()
        }
    }
}
