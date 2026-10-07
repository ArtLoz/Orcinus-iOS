import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppDocumentFoldersTests {
    @Test func aDocumentIsFoundDirectlyInTheFolderOnly() async throws {
        let sandbox = try Sandbox()
        let folders = AppDocumentFolders(directories: sandbox.directories)
        try sandbox.document("Parts/wheel.stl", "solid")
        try sandbox.document("Parts/old/axle.stl", "solid")
        let folder = AppDocumentAccess(directories: sandbox.directories).reference(to: sandbox.documents.appending(path: "Parts", directoryHint: .isDirectory))

        let found = try #require(await folders.find(folder: folder, name: "wheel.stl"))

        #expect(url(found).path(percentEncoded: false) == sandbox.documents.appending(path: "Parts/wheel.stl").path(percentEncoded: false))
        #expect(await folders.find(folder: folder, name: "axle.stl") == nil)
        #expect(await folders.find(folder: folder, name: "gone.stl") == nil)
        #expect(await folders.find(folder: reference(sandbox.documents.appending(path: "None")), name: "wheel.stl") == nil)
    }

    @Test func theFolderGoesByItsName() async throws {
        let sandbox = try Sandbox()
        let folders = AppDocumentFolders(directories: sandbox.directories)
        let folder = sandbox.documents.appending(path: "Benchy parts", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        #expect(await folders.displayName(folder: reference(folder)) == "Benchy parts")
        #expect(await folders.displayName(folder: reference(sandbox.documents.appending(path: "Gone"))) == "Gone")
    }

    @Test func aNewDocumentIsNumberedAsTheSystemNumbersACopyWhileItsNameIsTaken() async throws {
        let sandbox = try Sandbox()
        let folders = AppDocumentFolders(directories: sandbox.directories)
        let folder = reference(sandbox.documents.appending(path: "Meshes", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: url(folder), withIntermediateDirectories: true)

        let first = try #require(await folders.create(folder: folder, name: "part.stl", mimeType: "application/octet-stream"))
        let second = try #require(await folders.create(folder: folder, name: "part.stl", mimeType: "application/octet-stream"))
        let third = try #require(await folders.create(folder: folder, name: "part.stl", mimeType: "application/octet-stream"))
        let plain = try #require(await folders.create(folder: folder, name: "README", mimeType: "text/plain"))
        let slashed = try #require(await folders.create(folder: folder, name: "a/b.stl", mimeType: "application/octet-stream"))

        #expect([first, second, third, plain, slashed].map { url($0).lastPathComponent } == ["part.stl", "part 2.stl", "part 3.stl", "README", "a_b.stl"])
        #expect(names(url(folder)) == ["README", "a_b.stl", "part 2.stl", "part 3.stl", "part.stl"])
        #expect(try text(url(first)).isEmpty)
        #expect(await folders.create(folder: reference(sandbox.documents.appending(path: "Gone")), name: "part.stl", mimeType: "model/stl") == nil)
    }

    @Test func aDocumentMadeInAPickedFolderIsWrittenWithTheFoldersAccessWhereverTheFolderWent() async throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let folders = AppDocumentFolders(directories: sandbox.directories)
        let export = AppDocumentExport(directories: sandbox.directories)
        let picked = sandbox.documents.appending(path: "Meshes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let folder = access.reference(to: picked)
        let mesh = try sandbox.file(sandbox.directories.noBackup, "scene/objects/wheel.stl", "solid wheel")

        let document = try #require(await folders.create(folder: folder, name: "wheel.stl", mimeType: "application/octet-stream"))
        let moved = sandbox.documents.appending(path: "Moved meshes", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: picked, to: moved)

        // MeshFiles.toFolder(): the document is found and written through the folder, which its bookmark finds.
        #expect(await folders.find(folder: folder, name: "wheel.stl") == document)
        #expect(await export.copyTo(path: mesh.path(percentEncoded: false), document: document))
        #expect(try text(moved.appending(path: "wheel.stl")) == "solid wheel")
        #expect(access.describe(document: document)?.name == "wheel.stl")
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }
}
