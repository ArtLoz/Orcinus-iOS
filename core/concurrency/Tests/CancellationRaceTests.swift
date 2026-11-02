import CoreConcurrency
import Foundation
import Synchronization
import Testing

/// Whether a thread of a test has got to its end.
private final class Finished: Sendable {
    private let state = Mutex(false)

    func finish() {
        state.withLock { $0 = true }
    }

    var finished: Bool {
        state.withLock { $0 }
    }

    /// Waits up to `seconds` for the thread; false if it is stuck.
    func wait(seconds: Double) async -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        while !finished, Date.now < end {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return finished
    }
}

/// An observer's task cancelled while a value is handed to it. Cancelling a
/// task takes the task's own lock and runs its stream's onTermination under
/// it, which takes the flow's lock to forget the observer; handing a value to
/// a task that waits for one takes the task's lock too. So a flow that hands
/// values over under its own lock deadlocks with a cancellation: the app's
/// main thread then waits on the flow for good. The updates and the
/// cancellations run on threads of their own, so a deadlock leaves them stuck
/// and the test fails instead of hanging.
@Suite struct CancellationRaceTests {
    @Test func anObserverCancelledWhileTheFlowChangesDoesNotDeadlock() async {
        let flow = StateFlow(0)
        let updates = Finished()
        let observers = Finished()
        Thread {
            let end = Date.now.addingTimeInterval(2)
            var value = 0
            while Date.now < end {
                value += 1
                flow.update { $0 = value }
            }
            updates.finish()
        }.start()
        Thread {
            let end = Date.now.addingTimeInterval(2)
            while Date.now < end {
                let observer = Task { for await _ in flow.changes(of: { $0 }) {} }
                usleep(50)
                observer.cancel()
            }
            observers.finish()
        }.start()
        #expect(await updates.wait(seconds: 20), "The updates go on while observers come and go")
        #expect(await observers.wait(seconds: 20), "Observers come and go while the flow changes")
    }

    @Test func aReceiverCancelledWhileTheChannelSendsDoesNotDeadlock() async {
        let channel = ConflatedChannel<Int>()
        let sends = Finished()
        let receivers = Finished()
        Thread {
            let end = Date.now.addingTimeInterval(2)
            var value = 0
            while Date.now < end {
                value += 1
                channel.trySend(value)
            }
            sends.finish()
        }.start()
        Thread {
            let end = Date.now.addingTimeInterval(2)
            while Date.now < end {
                let receiver = Task { for await _ in channel.receiveAsFlow() {} }
                usleep(50)
                receiver.cancel()
            }
            receivers.finish()
        }.start()
        #expect(await sends.wait(seconds: 20), "The sends go on while receivers come and go")
        #expect(await receivers.wait(seconds: 20), "Receivers come and go while the channel sends")
    }
}
