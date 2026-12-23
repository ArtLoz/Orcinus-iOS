// Port of :slicing:api TextureDisplacementEditor.kt of the Android version.

import CoreModel

/// OrcaSlicer's texture displacement tool (GLGizmoTextureDisplacement): the
/// layer stack of an object's first model part and its bake. The object
/// keeps the stack and the layers' paint masks in its painted files; the masks
/// are painted with the painting tool of PaintKind.textureDisplacement.
public protocol TextureDisplacementEditor: Sendable {
    /// The stack of [plateObject], its layers' images written into files whose names start with [prefix].
    func textureDisplacement(plateObject: PlacedModel, profiles: SlicingProfileSelection, prefix: ScenePath) async -> TextureDisplacementOutcome

    /// The [edit] applied to [plateObject]'s stack: the state after it, with the object's painted files written anew.
    func editTextureDisplacement(
        plateObject: PlacedModel,
        edit: TextureLayerEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> TextureDisplacementOutcome

    /// The "Normal" view: every painted model part of [plateObject] displaced as
    /// Bake would; [progress] is told the percentage done, on any thread. A
    /// subdivision [job] previews the first model part subdivided as Subdivide
    /// would, an image adjustment the adjusted picture of its layer.
    func previewTextureDisplacement(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void,
        job: TextureJob
    ) async -> TextureDisplacementPreviewOutcome

    /// Bake: the painted parts of the object at [index] of [plate] displaced into
    /// real geometry, written as a load writes objects; a cancelled bake answers
    /// ModelLoadOutcome.Cancelled. Pro mode's Remesh, Subdivide and Smooth [job]s
    /// replace the parts' meshes as their buttons do, keeping the paint.
    func bakeTextureDisplacement(
        plate: [PlacedModel],
        index: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void,
        job: TextureJob
    ) async -> ModelLoadOutcome

    /// The preview or bake that runs stops at its next check; it returns at once, from any thread.
    func cancelTextureDisplacement()

    /// TextureLibrary: the shipped height maps, then the user's own.
    func textureLibrary() async -> [TextureLibraryEntry]

    /// The image at [source] saved among the user's own textures as [name].
    func importTexture(source: String, name: String) async -> TextureImportOutcome

    /// One of the user's own textures deleted; null when it went, else why it did not.
    func removeUserTexture(path: String) async -> String?
}

// The Kotlin interface's default arguments.
public extension TextureDisplacementEditor {
    func previewTextureDisplacement(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void = { _ in },
        job: TextureJob = .bake(TextureJob.Bake())
    ) async -> TextureDisplacementPreviewOutcome {
        await self.previewTextureDisplacement(plateObject: plateObject, profiles: profiles, prefix: prefix, progress: progress, job: job)
    }

    func bakeTextureDisplacement(
        plate: [PlacedModel],
        index: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void = { _ in },
        job: TextureJob = .bake(TextureJob.Bake())
    ) async -> ModelLoadOutcome {
        await self.bakeTextureDisplacement(plate: plate, index: index, profiles: profiles, prefix: prefix, progress: progress, job: job)
    }
}
