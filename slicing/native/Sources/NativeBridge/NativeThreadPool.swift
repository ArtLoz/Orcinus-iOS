// iOS's own: no Kotlin counterpart.

internal import OrcaEngine

extension NativeBindings {
    /// Keeps the first slice of the process from waiting for ever for the
    /// engine's threads (engine/bridge/thread_pool.hpp). Before the first slice.
    public static func prepareThreadPool() {
        orcinus.bridge.prepare_thread_pool()
    }
}
