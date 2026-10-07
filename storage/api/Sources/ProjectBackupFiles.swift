// Port of :storage:api ProjectBackupFiles.kt of the Android version.

import CoreModel

/// The folder of OrcaSlicer's project backup (Model::get_backup_path()): the
/// project written as ".3mf" while it has unsaved changes, with where it came
/// from ("origin.txt"), so a project the system or a crash ended with the app
/// can be restored when the app starts again.
public protocol ProjectBackupFiles: Sendable {
    /// Where the project is written before [commit] makes it the backup, so a write cut short leaves the backup before.
    func pendingFile() -> ScenePath

    /// The written project becomes the backup, with the project's [origin]; false when it could not.
    func commit(origin: BackupOrigin) -> Bool

    /// has_restore_data(): the backup an earlier run left, or null for none.
    func read() -> ProjectBackup?

    /// remove_backup(model, false): the project goes, the folder stays.
    func removeProject()

    /// remove_backup(model, true): the whole folder goes.
    func removeAll()
}

/// origin.txt: the document the project was opened from or saved to and the
/// name it goes by; none for an untitled project.
public struct BackupOrigin: Hashable, Sendable {
    public var document: ExternalDocumentReference?
    public var name: String?

    public init(document: ExternalDocumentReference?, name: String?) {
        self.document = document
        self.name = name
    }
}

/// A backup of a project: its file and its origin.
public struct ProjectBackup: Hashable, Sendable {
    public var file: ModelPath
    public var origin: BackupOrigin

    public init(file: ModelPath, origin: BackupOrigin) {
        self.file = file
        self.origin = origin
    }
}
