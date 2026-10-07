// Port of :storage:android AppSceneFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// Scene geometry in the app's no-backup storage: files/scene/plate, objects, and toolpaths.
public final class AppSceneFiles: SceneFiles {
    private let root: File
    private let plate: File
    private let objects: File
    private let toolpaths: File
    private let svg: File

    public init(directories: AppDirectories) {
        root = File(directories.noBackup, "scene")
        plate = File(root, "plate")
        objects = File(root, "objects")
        toolpaths = File(root, "toolpaths")
        svg = File(root, "svg")
    }

    public func plateDirectory() -> ScenePath {
        plate.mkdirs()
        return ScenePath(plate.absolutePath)
    }

    public func newObjectMesh() -> ScenePath {
        objects.mkdirs()
        return ScenePath(File(objects, "\(randomUUID()).mesh").absolutePath)
    }

    public func newPaintedMeshes() -> ScenePath {
        objects.mkdirs()
        return ScenePath(File(objects, "painted-\(randomUUID())").absolutePath)
    }

    public func newCutMeshes() -> ScenePath {
        objects.mkdirs()
        return ScenePath(File(objects, "cut-\(randomUUID())").absolutePath)
    }

    public func newImportPrefix() -> ScenePath {
        objects.mkdirs()
        return ScenePath(File(objects, "import-\(randomUUID())").absolutePath)
    }

    public func deleteImport(prefix: ScenePath) {
        let start = File(prefix.value)
        if start.parentFile != objects { return }
        // A project's information is a folder of its own (LoadedProject.info).
        objects.listFiles()?.filter { $0.name.hasPrefix(start.name + "-") }.forEach { $0.deleteRecursively() }
    }

    public func deleteObjectMesh(mesh: ScenePath) {
        let file = File(mesh.value)
        if file.parentFile == objects { file.delete() }
    }

    public func sizeOf(path: ScenePath) -> Int64 { File(path.value).length() }

    public func openPainting(path: ScenePath) -> FileHandle? {
        let file = File(path.value)
        return file.isFile ? try? file.inputStream() : nil
    }

    public func deleteAllObjectMeshes() {
        objects.listFiles()?.forEach { $0.deleteRecursively() }
    }

    public func newToolpaths() -> ScenePath {
        toolpaths.mkdirs()
        return ScenePath(File(toolpaths, "\(randomUUID()).toolpaths").absolutePath)
    }

    public func wipeTowerMeshOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + Self.wipeTowerSuffix) }

    public func sliceInfoOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + Self.sliceInfoSuffix) }

    // Not kept by deleteToolpathsExcept(): the G-code holds the thumbnails once it is written.
    public func thumbnailOf(toolpaths: ScenePath, size: ThumbnailSize) -> ScenePath {
        ScenePath("\(toolpaths.value).thumbnail-\(size.width)x\(size.height).rgba")
    }

    public func deleteToolpathsExcept(keep: some Collection<ScenePath>) {
        let kept = Set(keep.flatMap { [File($0.value), File(wipeTowerMeshOf(toolpaths: $0).value), File(sliceInfoOf(toolpaths: $0).value)] })
        toolpaths.listFiles()?.filter { !kept.contains($0) }.forEach { $0.delete() }
    }

    public func svgPreview() -> ScenePath {
        svg.mkdirs()
        return ScenePath(File(svg, "preview.png").absolutePath)
    }

    // A folder of its own keeps the name, which names the SVG.
    public func newSavedSvg(name: String) -> ScenePath {
        let folder = File(svg, "saved-\(randomUUID())")
        folder.mkdirs()
        return ScenePath(File(folder, name.replacingOccurrences(of: "/", with: "_")).absolutePath)
    }

    /// The wipe tower of a slice lies beside its toolpaths.
    private static let wipeTowerSuffix = ".tower.mesh"

    /// The slice info of a slice lies beside its toolpaths.
    private static let sliceInfoSuffix = ".slice.json"
}
