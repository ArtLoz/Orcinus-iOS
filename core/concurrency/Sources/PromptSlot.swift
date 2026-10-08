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
        /// Set once the asker waits.
        var continuation: CheckedContinuation<Answer?, Never>?
        /// An answer given before the asker waits, which it takes when it does.
        var early: Answer??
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
        await ask {}
    }

    /// Listens for the answer, then calls `show`, which shows the question,
    /// and waits for `answer(_:)`, as Kotlin keeps its `CompletableDeferred`
    /// before it shows the question in the state: an answer given as soon as
    /// the question shows is not lost. Nil when the question is replaced or
    /// the task is cancelled.
    public func ask(_ show: () -> Void) async -> Answer? {
        let (id, replaced) = state.withLock { state -> (Int, CheckedContinuation<Answer?, Never>?) in
            defer { state.nextId += 1 }
            let replaced = state.pending?.continuation
            state.pending = Pending(id: state.nextId)
            return (state.nextId, replaced)
        }
        replaced?.resume(returning: nil)
        show()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let resume = state.withLock { state -> Answer?? in
                    guard var pending = state.pending, pending.id == id else {
                        // Replaced before it waited.
                        return .some(nil)
                    }
                    if let early = pending.early {
                        state.pending = nil
                        return .some(early)
                    }
                    pending.continuation = continuation
                    state.pending = pending
                    return nil
                }
                if let resume {
                    continuation.resume(returning: resume)
                } else if Task.isCancelled {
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
            guard var pending = state.pending else { return nil }
            guard let continuation = pending.continuation else {
                // Shown, not yet waited for: the asker takes it when it waits.
                if pending.early == nil {
                    pending.early = .some(answer)
                    state.pending = pending
                }
                return nil
            }
            state.pending = nil
            return continuation
        }
        pending?.resume(returning: answer)
    }

    private func resolve(id: Int, with answer: Answer?) {
        let pending = state.withLock { state -> CheckedContinuation<Answer?, Never>? in
            guard var pending = state.pending, pending.id == id else { return nil }
            guard let continuation = pending.continuation else {
                if pending.early == nil {
                    pending.early = .some(answer)
                    state.pending = pending
                }
                return nil
            }
            state.pending = nil
            return continuation
        }
        pending?.resume(returning: answer)
    }
}
