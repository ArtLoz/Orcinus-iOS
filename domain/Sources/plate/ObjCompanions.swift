import CoreConcurrency
import CoreModel
import Foundation
import StorageAPI

/// The MTL files and textures an OBJ file names beside it, which load_obj()
/// and obj_to_textured_mesh() read from the OBJ file's folder: iOS's
/// document picker gives the app the OBJ file alone. Before the load, they
/// are copied beside the app's copy from a folder the user granted before;
/// when some are still missing, the load waits on the plate while the user
/// grants the folder that holds them, whose access the app keeps, or goes
/// on without them, as the desktop app loads an OBJ file whose files are not there.
public final class ObjCompanionsPrompt: Sendable {
    private let companions: any ModelCompanions
    private let repository: any PlateRepository

    public init(companions: any ModelCompanions, repository: any PlateRepository) {
        self.companions = companions
        self.repository = repository
    }

    /// The outer null is a load cancelled while it waits; the inner one the answer without a folder.
    private let reply = PromptSlot<ExternalDocumentReference?>()

    /// Brings the files of [model], the copy of [document] named [name], beside it, asking for their folder when needed.
    public func complete(_ model: ModelPath, _ name: String, _ document: ExternalDocumentReference) async {
        if model.value.range(of: Self.obj, options: [.caseInsensitive, .anchored, .backwards]) == nil { return }
        let missing = await companions.fetch(model: model, document: document)
        if missing.isEmpty || Task.isCancelled { return }
        let folder = companions.folderOf(document: document)
        let answer = await reply.ask {
            repository.update { $0.objFolder = ObjFolderQuestion(name: name, missing: missing, folder: folder) }
        }
        repository.update { $0.objFolder = nil }
        if let folder = answer ?? nil { _ = await companions.fetch(model: model, document: document, folder: folder) }
    }

    /// The folder the user picked, or null for loading without the files.
    public func answer(_ folder: ExternalDocumentReference?) {
        reply.answer(folder)
    }

    private static let obj = ".obj"
}
