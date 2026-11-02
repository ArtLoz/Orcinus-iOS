import Synchronization

/// Kotlin's `Channel(Channel.CONFLATED)` that the page receives from with
/// receiveAsFlow(): the last element sent waits until it is received, and a
/// collection that ends leaves the channel open for the next one. An
/// AsyncStream finishes once the task iterating it is cancelled, which the
/// page's task is when a page is pushed over it, as the setting's own page is.
public final class ConflatedChannel<Element: Sendable>: Sendable {
    private struct State {
        /// The element sent while nothing received.
        var element: Element?
        var receiver: AsyncStream<Element>.Continuation?
        var receivers = 0
    }

    private let state = Mutex(State())
    /// iOS: held while an element is handed to the receiver, outside `state`,
    /// for StateFlow's reason: under `state`, a handover deadlocked with the
    /// cancellation of the receiving task, whose onTermination takes `state`.
    private let handover = Mutex(())

    public init() {}

    public func trySend(_ element: Element) {
        handover.withLock { _ in
            var receiver = state.withLock { state -> (id: Int, continuation: AsyncStream<Element>.Continuation)? in
                guard let receiver = state.receiver else {
                    state.element = element
                    return nil
                }
                return (state.receivers, receiver)
            }
            while let current = receiver {
                switch current.continuation.yield(element) {
                // A newer element replaces one the receiver has not taken yet.
                case .enqueued, .dropped: return
                default: break
                }
                // The receiver has gone: the element waits, unless another
                // receiver came meanwhile.
                receiver = state.withLock { state in
                    if state.receivers == current.id {
                        state.receiver = nil
                        state.element = element
                        return nil
                    }
                    guard let receiver = state.receiver else {
                        state.element = element
                        return nil
                    }
                    return (state.receivers, receiver)
                }
            }
        }
    }

    /// The elements, from the one waiting, for one collection.
    public func receiveAsFlow() -> AsyncStream<Element> {
        let (stream, continuation) = AsyncStream.makeStream(of: Element.self, bufferingPolicy: .bufferingNewest(1))
        let receiver = state.withLock { state -> Int in
            state.receivers += 1
            state.receiver = continuation
            if let element = state.element {
                state.element = nil
                continuation.yield(element)
            }
            return state.receivers
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { state in
                if state.receivers == receiver { state.receiver = nil }
            }
        }
        return stream
    }
}
