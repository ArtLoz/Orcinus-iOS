// iOS's own: no Kotlin counterpart.

internal import OrcaEngine

extension NativeBindings {
    /// Gives back the memory the engine keeps after a job
    /// (engine/bridge/memory.hpp). iOS alone: Android's engine is a process of
    /// its own, whose memory is not the app's.
    public static func releaseUnusedMemory() {
        orcinus.bridge.release_unused_memory()
    }
}
