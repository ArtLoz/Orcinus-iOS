// Port of :slicing:api PlateMeasurer.kt of the Android version.

import CoreModel

/// OrcaSlicer's measuring tool (GLGizmoMeasure): the engine keeps a
/// Measure::Measuring of every measured volume and the tool's two selections
/// from [beginMeasure] to [endMeasure]; every other call works on them.
public protocol PlateMeasurer: Sendable {
    /// The tool opens on the [volumes] of [plate], with the presets of
    /// [profiles]; in the [assemblyView], where the copies stand in the
    /// assembly, on their model parts.
    func beginMeasure(plate: [PlacedModel], volumes: [MeasuredVolume], profiles: SlicingProfileSelection, assemblyView: Bool) async -> MeasureOutcome

    /// on_render(): what is under the finger along [ray].
    func hoverMeasure(ray: MeasureRay) async -> MeasureHoverOutcome

    /// on_mouse() for a left press along [ray]: the feature or centre there is selected or deselected.
    func selectMeasure(ray: MeasureRay) async -> MeasureOutcome

    /// reset_feature1(), reset_feature2() or reset_all_feature().
    func resetMeasure(reset: MeasureReset) async -> MeasureOutcome

    /// The dimensioning's "Edit to scale": the selection of [plate] scaled by
    /// [ratio], the objects that changed written with [prefix], and the
    /// selections following them.
    func scaleMeasure(plate: [PlacedModel], ratio: Double, profiles: SlicingProfileSelection, prefix: ScenePath) async -> MeasureEditOutcome

    /// The assembly tool's [action] with its [values] (a displacement in the
    /// world, a selection's index, degrees or millimetres), the objects that
    /// changed written with [prefix], and the selections following them.
    func assembleMeasure(
        plate: [PlacedModel],
        action: AssemblyAction,
        values: [Double],
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> MeasureEditOutcome

    func endMeasure() async
}

public extension PlateMeasurer {
    func beginMeasure(
        plate: [PlacedModel],
        volumes: [MeasuredVolume],
        profiles: SlicingProfileSelection,
        assemblyView: Bool = false
    ) async -> MeasureOutcome {
        await self.beginMeasure(plate: plate, volumes: volumes, profiles: profiles, assemblyView: assemblyView)
    }
}
