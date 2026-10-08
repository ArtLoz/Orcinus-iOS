import Foundation
import UIKit

/// iOS ends an app that draws with OpenGL ES once it is in the background.
/// The thumbnails are drawn off the screen, on a thread of their own, for a
/// slice or a save the app started, which may still run after the user left
/// it (Slice all's next plate, an auto slice, an upload's project). They are
/// drawn only while the app is in the foreground, and the app does not finish
/// entering the background before a drawing in progress ends. A drawing it
/// refuses throws Inactive, which drops the picture as a failed one is, as
/// the slice and the save already do. The Android version needs none of this.
enum GLForeground {
    /// The app is in the background: nothing is drawn.
    struct Inactive: Error {}

    private final class State: @unchecked Sendable {
        /// Held while a drawing runs, so entering the background waits for it.
        let lock = NSLock()
        var foreground = true
        var started = false
    }

    private static let state = State()

    /// Runs `body`, which draws, while the app is in the foreground; throws
    /// Inactive while it is in the background.
    static func draw<T>(_ body: () throws -> T) throws -> T {
        state.lock.lock()
        defer { state.lock.unlock() }
        guard state.foreground else { throw Inactive() }
        return try body()
    }

    /// Follows the app into and out of the background, once per process.
    @MainActor
    static func start() {
        if state.lock.withLock({ () -> Bool in
            defer { state.started = true }
            return state.started
        }) { return }
        let center = NotificationCenter.default
        state.lock.withLock { state.foreground = UIApplication.shared.applicationState != .background }
        // Delivered on the main thread as the app changes state, before it
        // goes on: entering the background waits here for a drawing to end.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
            state.lock.withLock { state.foreground = false }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in
            state.lock.withLock { state.foreground = true }
        }
    }
}
