import Foundation

/// The thread the engine runs on, one job at a time: the iOS counterpart of
/// the Android version's :slicer process, which iOS does not allow. It lives
/// as long as the app's process, as that process does.
///
/// Its stack is 16 MB, what OrcaSlicer gives its own threads
/// (Slic3r::create_thread, Thread.hpp); a secondary thread of iOS gets 512 KB,
/// which deep recursion in the engine would overflow. Jobs only ever carry
/// Swift values in and out: C++ values live inside a job.
final class EngineThread: @unchecked Sendable {
    private let condition = NSCondition()
    private var jobs: [@Sendable () -> Void] = []

    init(name: String = "OrcaSlicer engine") {
        let thread = Thread { [self] in run() }
        thread.name = name
        thread.stackSize = 16 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// Runs `work` on the engine thread after the jobs before it.
    func perform<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            condition.lock()
            jobs.append { continuation.resume(returning: work()) }
            condition.signal()
            condition.unlock()
        }
    }

    private func run() -> Never {
        while true {
            condition.lock()
            while jobs.isEmpty {
                condition.wait()
            }
            let job = jobs.removeFirst()
            condition.unlock()
            job()
        }
    }
}
