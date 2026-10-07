// Port of :storage:android AppProjectBackupFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The backup folder in the app's own storage, which the device's backup does
/// not copy: ".3mf" and "origin.txt" as OrcaSlicer names them, the origin's
/// document and name each on a line of its own. The engine, which runs in the
/// app's process on iOS, writes the project into the pending file.
public final class AppProjectBackupFiles: ProjectBackupFiles {
    private let folder: File
    private let project: File
    private let pending: File
    private let origin: File

    public init(directories: AppDirectories) {
        folder = File(directories.noBackup, "backup")
        project = File(folder, ".3mf")
        pending = File(folder, ".3mf.part")
        origin = File(folder, "origin.txt")
    }

    public func pendingFile() -> ScenePath {
        folder.mkdirs()
        pending.delete()
        return ScenePath(pending.absolutePath)
    }

    public func commit(origin: BackupOrigin) -> Bool {
        do {
            try self.origin.writeText((origin.document?.value ?? "") + "\n" + (origin.name ?? "") + "\n")
            if !pending.renameTo(project) { throw IOException("Cannot rename \(pending.path)") }
            return true
        } catch {
            logWarning(Self.tag, "Cannot keep the project backup", error)
            return false
        }
    }

    public func read() -> ProjectBackup? {
        if !project.isFile { return nil }
        let lines: [String]
        do {
            lines = origin.isFile ? try origin.readLines() : []
        } catch {
            logWarning(Self.tag, "Unreadable backup origin", error)
            lines = []
        }
        return ProjectBackup(
            file: ModelPath(project.absolutePath),
            origin: BackupOrigin(
                document: lines.getOrNull(0).flatMap { $0.isEmpty ? nil : ExternalDocumentReference($0) },
                name: lines.getOrNull(1).flatMap { $0.isEmpty ? nil : $0 }
            )
        )
    }

    public func removeProject() {
        project.delete()
        pending.delete()
    }

    public func removeAll() {
        folder.deleteRecursively()
    }

    private static let tag = "AppProjectBackupFiles"
}
