// Port of :storage:api SceneFiles.kt of the Android version.

import CoreModel
import Foundation

/// Where the engine writes geometry for the 3D view. The files are derived data:
/// the plate is described again and objects are inspected again whenever needed.
public protocol SceneFiles: Sendable {
    /// Directory for the plate's bed model and texture.
    func plateDirectory() -> ScenePath

    /// A new file for the mesh of an object put on the plate.
    func newObjectMesh() -> ScenePath

    /// A new prefix for the meshes of a painted object, "<prefix>-<filament>.mesh".
    func newPaintedMeshes() -> ScenePath

    /// A new prefix for the outlines and sections the cut gizmo shows of its plane, "<prefix>-<n>.mesh".
    func newCutMeshes() -> ScenePath

    /// A new prefix for the meshes the engine writes for the objects of a model
    /// file, "<prefix>-<object>..." beside the other object meshes.
    func newImportPrefix() -> ScenePath

    /// Deletes every mesh written for [prefix], when its objects did not join the plate.
    func deleteImport(prefix: ScenePath)

    /// Deletes an object mesh that nothing shows any more.
    func deleteObjectMesh(mesh: ScenePath)

    /// Deletes every object mesh; objects do not outlive the process that placed them.
    func deleteAllObjectMeshes()

    /// The size of a file of the scene in bytes, 0 for one that is gone.
    func sizeOf(path: ScenePath) -> Int64

    /// The text of a volume's painting the engine wrote to [path]; null for a file that is gone.
    ///
    /// Java's Reader is a `FileHandle` here: a painting can be megabytes, which
    /// its reader (paintedKinds()) takes in pieces, and its text is ASCII, so
    /// its bytes are its characters.
    func openPainting(path: ScenePath) -> FileHandle?

    /// A new file for the toolpaths of a slice.
    func newToolpaths() -> ScenePath

    /// The wipe tower mesh of the slice whose toolpaths are [toolpaths], kept and deleted with them.
    func wipeTowerMeshOf(toolpaths: ScenePath) -> ScenePath

    /// The slice info of the slice whose toolpaths are [toolpaths], kept and deleted with them.
    func sliceInfoOf(toolpaths: ScenePath) -> ScenePath

    /// A thumbnail the G-code of the slice whose toolpaths are [toolpaths] carries; deleted once the slice is done.
    func thumbnailOf(toolpaths: ScenePath, size: ThumbnailSize) -> ScenePath

    /// Deletes every toolpaths file except [keep], the ones the results of the plates show.
    func deleteToolpathsExcept(keep: some Collection<ScenePath>)

    /// The picture of the SVG the SVG tool shows, written anew for every SVG it opens on.
    func svgPreview() -> ScenePath

    /// A new file named [name] for an SVG the SVG tool saves, which the SVG reloads from afterwards.
    func newSavedSvg(name: String) -> ScenePath
}

public extension SceneFiles {
    func sizeOf(path: ScenePath) -> Int64 { 0 }

    func openPainting(path: ScenePath) -> FileHandle? { nil }
}
