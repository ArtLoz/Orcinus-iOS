import CoreModel
import StorageAPI

/// ProjectPanel and its editor (AuxiliaryPanel, DesignerPanel): what the
/// project holds besides its objects, read and changed in the directory the
/// engine writes into the next save (PlateProject.info). A project without one
/// gets it with its first change, as the desktop model always has its
/// Model::get_auxiliary_file_temp_path(). A file added and a cover chosen mark
/// the project changed (put_other_changes() and set_plater_dirty()); the
/// texts do not, as on the desktop.
public final class ProjectInfoUseCase: Sendable {
    private let files: any ProjectInfoFiles
    private let repository: any PlateRepository

    public init(files: any ProjectInfoFiles, repository: any PlateRepository) {
        self.files = files
        self.repository = repository
    }

    /// The information of the plate's project; none for a project without its directory.
    public func read() async -> ProjectInfo {
        repository.state.value.project.info.map { files.read(directory: $0) } ?? ProjectInfo()
    }

    public func setDesigner(_ designer: String) async -> ProjectInfo { await change { files.setDesigner(directory: $0, designer: designer) } }

    public func setModelName(_ name: String) async -> ProjectInfo { await change { files.setModelName(directory: $0, name: name) } }

    public func setLicense(_ license: String) async -> ProjectInfo { await change { files.setLicense(directory: $0, license: license) } }

    public func setDescription(_ description: String) async -> ProjectInfo { await change { files.setDescription(directory: $0, description: description) } }

    /// AuxiliaryPanel::on_import_file(): the files the user chose join [folder].
    public func `import`(_ folder: AuxiliaryFolder, _ documents: [ExternalDocumentReference]) async -> ProjectInfo {
        var imported = false
        let info = await change { directory in
            for document in documents {
                if files.import(directory: directory, folder: folder, document: document) { imported = true }
            }
        }
        if imported { markChanged() }
        return info
    }

    /// AuFile::on_input_enter(): the file's new name, or why it keeps its old one.
    public func rename(_ file: AuxiliaryFile, _ name: String) async -> AuxiliaryRename { files.rename(file: file.path, name: name) }

    public func delete(_ file: AuxiliaryFile) async -> ProjectInfo { await change { files.delete(directory: $0, file: file.path) } }

    /// AuFile::on_set_cover()
    public func setCover(_ file: AuxiliaryFile) async -> ProjectInfo {
        let info = await change { files.setCover(directory: $0, file: file.path) }
        markChanged()
        return info
    }

    private func change(_ action: (ScenePath) -> Void) async -> ProjectInfo {
        let directory = directory()
        action(directory)
        return files.read(directory: directory)
    }

    private func directory() -> ScenePath {
        if let info = repository.state.value.project.info { return info }
        let created = files.newDirectory()
        var directory = created
        repository.update { state in
            if let kept = state.project.info {
                directory = kept
            } else {
                state.project.info = created
            }
        }
        return directory
    }

    private func markChanged() { repository.update { $0 = $0.withOtherChanges() } }
}
