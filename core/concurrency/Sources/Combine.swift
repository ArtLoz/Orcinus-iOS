import Synchronization

/// Kotlin's `combine(a, b) { x, y -> … }.distinctUntilChanged()` of two state
/// flows: `transform` of their newest values, at once and each time either
/// changes, unless equal to what it gave last. A slow observer sees only the
/// newest result, as with StateFlow.
public func combine<A, B, Result: Sendable & Equatable>(
    _ a: StateFlow<A>,
    _ b: StateFlow<B>,
    _ transform: @escaping @Sendable (A, B) -> Result
) -> AsyncStream<Result> {
    let latest = Latest((a.value, b.value))
    return combined(
        { yield in
            let first = Task {
                for await value in a.values() {
                    yield(latest.values.withLock { latest in
                        latest.0 = value
                        return transform(latest.0, latest.1)
                    })
                }
            }
            let second = Task {
                for await value in b.values() {
                    yield(latest.values.withLock { latest in
                        latest.1 = value
                        return transform(latest.0, latest.1)
                    })
                }
            }
            return [first, second]
        }
    )
}

/// Kotlin's `combine(a, b, c) { x, y, z -> … }.distinctUntilChanged()` of three state flows.
public func combine<A, B, C, Result: Sendable & Equatable>(
    _ a: StateFlow<A>,
    _ b: StateFlow<B>,
    _ c: StateFlow<C>,
    _ transform: @escaping @Sendable (A, B, C) -> Result
) -> AsyncStream<Result> {
    let latest = Latest((a.value, b.value, c.value))
    return combined(
        { yield in
            let first = Task {
                for await value in a.values() {
                    yield(latest.values.withLock { latest in
                        latest.0 = value
                        return transform(latest.0, latest.1, latest.2)
                    })
                }
            }
            let second = Task {
                for await value in b.values() {
                    yield(latest.values.withLock { latest in
                        latest.1 = value
                        return transform(latest.0, latest.1, latest.2)
                    })
                }
            }
            let third = Task {
                for await value in c.values() {
                    yield(latest.values.withLock { latest in
                        latest.2 = value
                        return transform(latest.0, latest.1, latest.2)
                    })
                }
            }
            return [first, second, third]
        }
    )
}

/// The stream the collecting tasks feed, each result once unless it repeats
/// the last; ending the stream cancels them.
private func combined<Result: Sendable & Equatable>(
    _ start: @Sendable (_ yield: @escaping @Sendable (Result) -> Void) -> [Task<Void, Never>]
) -> AsyncStream<Result> {
    let (stream, continuation) = AsyncStream.makeStream(of: Result.self, bufferingPolicy: .bufferingNewest(1))
    let last = Latest<Result?>(nil)
    let tasks = start { result in
        // Under the lock, so two flows changing at once yield in the order they were computed.
        last.values.withLock { last in
            if result != last {
                last = result
                continuation.yield(result)
            }
        }
    }
    continuation.onTermination = { _ in
        for task in tasks { task.cancel() }
    }
    return stream
}

/// The newest values of the flows a combination collects, shared by its tasks.
private final class Latest<Values: Sendable>: Sendable {
    let values: Mutex<Values>

    init(_ values: Values) {
        self.values = Mutex(values)
    }
}
