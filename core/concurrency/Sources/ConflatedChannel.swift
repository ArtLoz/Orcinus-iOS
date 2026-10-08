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

    public init() {}

    public func trySend(_ element: Element) {
        state.withLock { state in
            if let receiver = state.receiver {
                switch receiver.yield(element) {
                // A newer element replaces one the receiver has not taken yet.
                case .enqueued, .dropped: return
                case .terminated: state.receiver = nil
                @unknown default: state.receiver = nil
                }
            }
            state.element = element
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
