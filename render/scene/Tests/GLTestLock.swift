import Foundation

/// The simulator's OpenGL ES hangs in a draw call when contexts on several
/// threads draw at once, which Swift Testing's parallel tests do: the tests
/// that use a context take turns.
enum GLTestLock {
    private static let lock = NSLock()

    static func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
