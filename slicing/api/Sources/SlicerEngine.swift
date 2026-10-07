// Port of the Android version's :slicing:api SlicerEngine.kt, the part the
// app uses so far. No OrcaSlicer, C++ or UIKit type may appear in these ports.

import CoreModel

/// Stable port into a slicing engine.
public protocol SlicerEngine: Sendable {
    /// Prepares the engine on first use and reports whether it can slice.
    func status() async -> EngineStatus

    /// Returns when the job ends. Cancelling the calling task cancels the job.
    /// Progress may arrive on any thread.
    func slice(_ request: SliceRequest, progress: @escaping @Sendable (SliceProgress) -> Void) async -> SliceOutcome

    /// Returns true only when the active job accepted the cancellation.
    func cancel(_ jobId: SliceJobId) async -> Bool
}

/// OrcaSlicer's presets as its sidebar and Setup Wizard see them. The engine
/// keeps the selection in its app configuration, which outlives the process.
public protocol PresetManager: Sendable {
    /// The presets the sidebar offers for the selection the engine remembers.
    func presets() async -> PresetsOutcome

    /// The Setup Wizard closed while no printer is installed: OrcaSlicer's
    /// default printer and filament.
    func applyDefaultSetup() async -> PresetsOutcome
}
