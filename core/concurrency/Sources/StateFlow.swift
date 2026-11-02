import Synchronization

/// A value that changes over time, which one writer updates atomically and
/// any number of readers observe: Kotlin's `MutableStateFlow`, which the
/// Android version's plate repository is.
///
/// As `StateFlow`, an update to an equal value is not emitted, and an observer
/// that falls behind sees only the newest value, never a backlog.
public final class StateFlow<Value: Sendable & Equatable>: Sendable {
    private struct State {
        var value: Value
        /// Counts the changes of `value`.
        var version = 0
        var observers: [Int: Observer] = [:]
        var nextObserver = 0
    }

    private struct Observer {
        let continuation: AsyncStream<Value>.Continuation
        /// The version of the value it was last handed.
        var version: Int
    }

    private let state: Mutex<State>
    /// iOS: held while values are handed to the observers, outside `state`.
    /// Handing a value to a task that waits for one takes the task's lock,
    /// and cancelling a task takes that lock and then, in its stream's
    /// onTermination, `state`: handed over under `state`, a value deadlocked
    /// with a cancellation, and the main thread waited on the flow for good.
    /// One handover at a time, each of the newest value, keeps the newest
    /// last for every observer.
    private let handover = Mutex(())

    public init(_ value: Value) {
        state = Mutex(State(value: value))
    }

    /// The current value.
    public var value: Value {
        state.withLock { $0.value }
    }

    /// Changes the value atomically, as `MutableStateFlow.update`, and returns
    /// what `body` returns. Observers see the new value unless it is equal to
    /// the old one.
    @discardableResult
    public func update<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        let (result, changed) = try state.withLock { state in
            let old = state.value
            let result = try body(&state.value)
            let changed = state.value != old
            if changed { state.version += 1 }
            return (result, changed)
        }
        if changed { handOver() }
        return result
    }

    /// Hands the newest value to the observers that have not had it yet.
    private func handOver() {
        handover.withLock { _ in
            let (value, due) = state.withLock { state in
                var due: [AsyncStream<Value>.Continuation] = []
                for (id, observer) in state.observers where observer.version < state.version {
                    state.observers[id]?.version = state.version
                    due.append(observer.continuation)
                }
                return (state.value, due)
            }
            for continuation in due {
                continuation.yield(value)
            }
        }
    }

    /// The current value, then every new one; the newest only, for a slow observer.
    public func values() -> AsyncStream<Value> {
        let (stream, continuation) = AsyncStream.makeStream(of: Value.self, bufferingPolicy: .bufferingNewest(1))
        let id = state.withLock { state in
            let id = state.nextObserver
            state.nextObserver += 1
            state.observers[id] = Observer(continuation: continuation, version: state.version)
            // Under the lock, as nothing waits on the new stream yet.
            continuation.yield(state.value)
            return id
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.observers.removeValue(forKey: id) }
        }
        return stream
    }

    /// A part of the value as it changes: `state.map { … }.distinctUntilChanged()`.
    public func changes<Part: Sendable & Equatable>(of part: @escaping @Sendable (Value) -> Part) -> AsyncStream<Part> {
        let values = values()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: Part?
                for await value in values {
                    let next = part(value)
                    if next != last {
                        last = next
                        continuation.yield(next)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension StateFlow {
    /// Kotlin's `state.first { predicate }`: the current value when it matches,
    /// or else the first later one that does. A cancelled task stops waiting
    /// with CancellationError, as Kotlin's first() throws CancellationException.
    public func first(where predicate: @Sendable (Value) -> Bool) async throws -> Value {
        for await value in values() where predicate(value) {
            return value
        }
        throw CancellationError()
    }
}
