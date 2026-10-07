// Port of :storage:api ProjectInfoFiles.kt of the Android version.

import CoreModel

/// The directory that holds what a project holds besides its objects, as the
/// engine keeps it for the next save (info.json and the Auxiliaries folder,
/// Model::get_auxiliary_file_temp_path()), and the changes the Project tab's
/// editor makes to it (AuxiliaryPanel and DesignerPanel).
public protocol ProjectInfoFiles: Sendable {
    /// A new directory for the information of a project that has none yet.
    func newDirectory() -> ScenePath

    /// ProjectPanel::on_reload() and Reload(): the information, the default folders made where they are missing.
    func read(directory: ScenePath) -> ProjectInfo

    /// DesignerPanel::on_input_enter_designer(): Model::SetDesigner(), which clears the designer's user id.
    func setDesigner(directory: ScenePath, designer: String)

    /// on_input_enter_model(), on_select_license() and on_input_enter_description(), into the model's information (ensure_model_info()).
    func setModelName(directory: ScenePath, name: String)

    func setLicense(directory: ScenePath, license: String)

    func setDescription(directory: ScenePath, description: String)

    /// AuxiliaryPanel::on_import_file(): [document] copied into [folder], under
    /// its own name, or with the time of day added when the folder has a file
    /// of that name; false when it could not be copied.
    func `import`(directory: ScenePath, folder: AuxiliaryFolder, document: ExternalDocumentReference) -> Bool

    /// AuFile::on_input_enter(): the file named [name], its extension kept, unless the name is not allowed.
    func rename(file: ScenePath, name: String) -> AuxiliaryRename

    /// AuFile::on_set_delete(): the file goes, and the cover's pictures with it when it was the cover.
    func delete(directory: ScenePath, file: ScenePath)

    /// AuFile::on_set_cover(): the picture is the model's cover, and its pictures for the 3MF file and the printer are made.
    func setCover(directory: ScenePath, file: ScenePath)
}
