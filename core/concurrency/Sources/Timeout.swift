/// Kotlin's withTimeoutOrNull: `operation`'s result, or nil once `timeout` has
/// passed, when `operation` is cancelled; nil too when `operation` throws.
public func withTimeoutOrNull<Result: Sendable>(
    _ timeout: Duration,
    _ operation: @escaping @Sendable () async throws -> Result
) async -> Result? {
    await withTaskGroup(of: Result?.self) { group in
        group.addTask { try? await operation() }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}
