// Port of :slicing:api BrimEarsEditor.kt of the Android version.

import CoreModel

/// OrcaSlicer's brim ears tool (GLGizmoBrimEars): the engine keeps the first
/// layer and the model parts of the copy from [beginBrimEars] to
/// [endBrimEars]; the ears are the object's ([PlacedModel.brimPoints]).
public protocol BrimEarsEditor: Sendable {
    /// The tool opens on the copy [instance] of the object at [index] of [plate].
    func beginBrimEars(plate: [PlacedModel], index: Int, instance: Int, profiles: SlicingProfileSelection) async -> BrimEarsOutcome

    /// Where a ray hits the copy's model parts, and the ear a press there places;
    /// null for no hit. The ray passes by what the tool's "Section view" clips
    /// ([clipping]; null while it clips nothing).
    func hitBrimEars(origin: Vector3, direction: Vector3, clipping: ClippingPlane?) async -> BrimEarHit?

    /// auto_generate(): [points] with the ears along the first layer's corners added.
    func generateBrimEars(points: [BrimPoint], maxAngle: Double, detectionRadius: Double, headDiameter: Double) async -> [BrimPoint]

    /// find_single(): the indexes of the ears that touch neither the first layer nor an ear that does.
    func checkBrimEars(points: [BrimPoint]) async -> [Int]

    func endBrimEars() async
}
