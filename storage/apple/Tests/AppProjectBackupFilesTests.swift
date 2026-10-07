import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppProjectBackupFilesTests {
    private func folder(_ sandbox: Sandbox) -> URL {
        sandbox.directories.noBackup.appending(path: "backup")
    }

    @Test func theWrittenProjectBecomesTheBackupWithItsOrigin() throws {
        let sandbox = try Sandbox()
        let backup = AppProjectBackupFiles(directories: sandbox.directories)
        let document = reference(sandbox.documents.appending(path: "Benchy hull.3mf"))

        let pending = backup.pendingFile()
        #expect(pending.value == folder(sandbox).appending(path: ".3mf.part").path(percentEncoded: false))
        try Data("project".utf8).write(to: URL(filePath: pending.value))
        #expect(backup.commit(origin: BackupOrigin(document: document, name: "Benchy hull")))

        #expect(try text(folder(sandbox).appending(path: "origin.txt")) == "\(document.value)\nBenchy hull\n")
        #expect(!exists(pending.value))
        let project = folder(sandbox).appending(path: ".3mf").path(percentEncoded: false)
        #expect(backup.read() == ProjectBackup(file: ModelPath(project), origin: BackupOrigin(document: document, name: "Benchy hull")))
        #expect(try text(project) == "project")
    }

    @Test func anUntitledProjectHasNoOriginAndAMissingOriginIsNone() throws {
        let sandbox = try Sandbox()
        let backup = AppProjectBackupFiles(directories: sandbox.directories)
        try Data("project".utf8).write(to: URL(filePath: backup.pendingFile().value))

        #expect(backup.commit(origin: BackupOrigin(document: nil, name: nil)))

        #expect(try text(folder(sandbox).appending(path: "origin.txt")) == "\n\n")
        #expect(backup.read()?.origin == BackupOrigin(document: nil, name: nil))
        try FileManager.default.removeItem(at: folder(sandbox).appending(path: "origin.txt"))
        #expect(backup.read()?.origin == BackupOrigin(document: nil, name: nil))
    }

    @Test func aProjectThatWasNotWrittenIsNoBackup() throws {
        let sandbox = try Sandbox()
        let backup = AppProjectBackupFiles(directories: sandbox.directories)
        let pending = backup.pendingFile()
        try Data("stale".utf8).write(to: URL(filePath: pending.value))

        // A new pending file starts without the one before.
        #expect(backup.pendingFile() == pending)
        #expect(!exists(pending.value))
        #expect(!backup.commit(origin: BackupOrigin(document: nil, name: "Cube")))
        #expect(backup.read() == nil)
    }

    @Test func theProjectGoesAndThenTheWholeFolder() throws {
        let sandbox = try Sandbox()
        let backup = AppProjectBackupFiles(directories: sandbox.directories)
        try Data("project".utf8).write(to: URL(filePath: backup.pendingFile().value))
        #expect(backup.commit(origin: BackupOrigin(document: nil, name: nil)))

        backup.removeProject()
        #expect(backup.read() == nil)
        #expect(names(folder(sandbox)) == ["origin.txt"])

        backup.removeAll()
        #expect(!exists(folder(sandbox)))
    }
}
