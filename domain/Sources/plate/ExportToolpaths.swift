import CoreModel
import StorageAPI

/// "Export toolpaths as OBJ" (Plater::export_toolpaths_to_obj()): the toolpaths
/// the preview shows written as an OBJ file, with their colours as materials in
/// a file beside it, which the OBJ file names (mtllib). The desktop app asks
/// for the OBJ file and writes the materials next to it; a phone's document
/// picker grants the one document picked, so the materials are saved in a
/// second one, offered under the name the OBJ file gives them.
public final class ExportToolpathsUseCase: Sendable {
    private let documents: any DocumentExport
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository

    public init(documents: any DocumentExport, sceneFiles: any SceneFiles, repository: any PlateRepository) {
        self.documents = documents
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// The materials of toolpaths written into an OBJ file, waiting for the document they go into.
    public final class Materials: Sendable {
        let prefix: ScenePath
        let path: String
        public let name: String

        init(prefix: ScenePath, path: String, name: String) {
            self.prefix = prefix
            self.path = path
            self.name = name
        }
    }

    /// Plater::priv::get_export_file(FT_OBJ): exportFileBase() with ".obj";
    /// [untitled] for none.
    public func suggestedName(_ untitled: String) -> String {
        let base = repository.state.value.exportFileBase() ?? untitled
        return "\(base).obj"
    }

    /// Writes the toolpaths with [write], which writes an OBJ file at the path
    /// it is given and its materials beside it, into [document]: the materials
    /// are named after the document as it was named. Null when the OBJ file
    /// could not be written; otherwise the materials, for [saveMaterials].
    public func writeToolpaths(
        _ document: ExternalDocumentReference,
        _ untitled: String,
        _ write: (_ path: String) async -> Bool
    ) async -> Materials? {
        let name = await documents.displayName(document: document) ?? suggestedName(untitled)
        let withoutObj = name.hasSuffix(".obj") ? String(name.dropLast(4)) : name
        let base = withoutObj.hasSuffix(".OBJ") ? String(withoutObj.dropLast(4)) : withoutObj
        let prefix = sceneFiles.newImportPrefix()
        let obj = "\(prefix.value)-toolpaths/\(base).obj"
        let materials = "\(prefix.value)-toolpaths/\(base).mtl"
        var written = await write(obj)
        if written { written = await documents.copyTo(path: obj, document: document) }
        if !written {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        return Materials(prefix: prefix, path: materials, name: "\(base).mtl")
    }

    /// Saves the [materials] into [document], or drops them for null; false when they could not be written.
    public func saveMaterials(_ materials: Materials, _ document: ExternalDocumentReference?) async -> Bool {
        defer { sceneFiles.deleteImport(prefix: materials.prefix) }
        guard let document else { return false }
        return await documents.copyTo(path: materials.path, document: document)
    }
}

extension PlateObject {
    /// ModelObject::get_export_filename(): the object's name, which the engine gives the calibration cube when it has none.
    func exportName() -> String { placed().name.ifEmpty(Domain.calibrationCube) }
}

extension PlateState {
    /// Plater::priv::get_export_file_path() of a file named after the plate: the
    /// project's name, or else the selected object's
    /// (ModelObject::get_export_filename()), the first object's with a printable
    /// copy (Model::propose_export_file_name_and_path()), or the first object's,
    /// without its extension; null for none, which the desktop app calls "Untitled".
    func exportFileBase() -> String? {
        if let name = project.name { return name }
        let meshes = LinkedHashSet(selectedInstances.map { $0.mesh })
        let selected = meshes.count == 1 ? objects.withMesh(meshes[0]) : nil
        let named = selected ?? objects.first { plateObject in plateObject.instances.contains { $0.printable } } ?? objects.first
        guard let name = named?.exportName() else { return nil }
        let base = if let dot = name.lastIndex(of: ".") { String(name[..<dot]) } else { name }
        return base.isEmpty ? nil : base
    }
}
