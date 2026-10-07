import Synchronization

/// A question a running operation asks the user and waits for: the Android
/// version's `CompletableDeferred`, with which a load waits for the STEP mesh
/// dialog, the OBJ colour dialog or a project's question.
///
/// One question at a time: asking again answers the earlier one with nil, and
/// so does cancelling the task that waits.
public final class PromptSlot<Answer: Sendable>: Sendable {
    private struct Pending {
        let id: Int
        let continuation: CheckedContinuation<Answer?, Never>
    }

    private struct State {
        var pending: Pending?
        var nextId = 0
    }

    private let state = Mutex(State())

    public init() {}

    /// Whether a question waits for its answer.
    public var isAsking: Bool {
        state.withLock { $0.pending != nil }
    }

    /// Waits for `answer(_:)`; nil when the question is replaced or the task is cancelled.
    public func ask() async -> Answer? {
        let id = state.withLock { state -> Int in
            defer { state.nextId += 1 }
            return state.nextId
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let replaced = state.withLock { state -> CheckedContinuation<Answer?, Never>? in
                    let replaced = state.pending?.continuation
                    state.pending = Pending(id: id, continuation: continuation)
                    return replaced
                }
                replaced?.resume(returning: nil)
                if Task.isCancelled {
                    resolve(id: id, with: nil)
                }
            }
        } onCancel: {
            resolve(id: id, with: nil)
        }
    }

    /// Answers the question that waits, if any.
    public func answer(_ answer: Answer?) {
        let pending = state.withLock { state -> CheckedContinuation<Answer?, Never>? in
            defer { state.pending = nil }
            return state.pending?.continuation
        }
        pending?.resume(returning: answer)
    }

    private func resolve(id: Int, with answer: Answer?) {
        let pending = state.withLock { state -> CheckedContinuation<Answer?, Never>? in
            guard let pending = state.pending, pending.id == id else { return nil }
            state.pending = nil
            return pending.continuation
        }
        pending?.resume(returning: answer)
    }
}
