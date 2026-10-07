// Port of :slicing:api LayerHeightEditor.kt of the Android version.

import CoreModel

/// The variable layer height of OrcaSlicer's 3D view (GLCanvas3D::LayersEditing):
/// the engine keeps the object being edited, its slicing parameters and the
/// profile from [begin] to [end]; every other call works on that object.
public protocol LayerHeightEditor: Sendable {
    /// Opens on the object at [index] of [plate], with the presets of [profiles] and the plate's settings.
    func begin(plate: [PlacedModel], index: Int, profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> LayerEditingOutcome

    /// adjust_layer_height_profile(): a press on the bar at [z], the band [bandWidth] around it changed by [strength].
    func edit(action: LayerHeightEdit, z: Double, strength: Double, bandWidth: Double) async -> LayerEditingOutcome

    /// layer_height_profile_adaptive() at [quality], 0 for the fastest and 1 for the finest.
    func adaptive(quality: Double) async -> LayerEditingOutcome

    /// smooth_height_profile()
    func smooth(radius: Int, keepMin: Bool) async -> LayerEditingOutcome

    /// The plain profile again.
    func reset() async -> LayerEditingOutcome

    /// accept_changes(): the profile edited on the bar becomes the object's.
    func accept() async -> LayerEditingOutcome

    func end() async
}
