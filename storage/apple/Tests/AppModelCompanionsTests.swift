import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

/// Android has no test of AppModelCompanions, which needs the system's
/// document providers; on iOS a folder of the test stands for a picked one.
@Suite struct AppModelCompanionsTests {
    /// The app's copy of the user's document at [path] under Documents, alone in a folder.
    private func imported(_ sandbox: Sandbox, _ path: String) async throws -> (model: ModelPath, document: ExternalDocumentReference) {
        let document = reference(sandbox.documents.appending(path: path))
        let outcome = await AppModelFileImporter(directories: sandbox.directories).importModel(reference: document)
        guard case .success(let success) = outcome else { throw CocoaError(.fileReadUnknown) }
        return (success.model.path, document)
    }

    private func beside(_ model: ModelPath, _ name: String) -> URL {
        URL(filePath: model.value).deletingLastPathComponent().appending(path: name)
    }

    private func cube(_ sandbox: Sandbox) throws {
        try sandbox.document("Models/cube/cube.obj", "mtllib cube.mtl\nv 0 0 0\n")
        try sandbox.document("Models/cube/Cube.MTL", "newmtl a\nmap_Kd textures\\Wood.png\n")
        try sandbox.document("Models/cube/textures/wood.PNG", "wood")
    }

    @Test func theFilesAreMissingUntilAFolderIsPicked() async throws {
        let sandbox = try Sandbox()
        try cube(sandbox)
        let companions = AppModelCompanions(directories: sandbox.directories)
        let (model, document) = try await imported(sandbox, "Models/cube/cube.obj")

        #expect(await companions.fetch(model: model, document: document) == ["cube.mtl"])
        #expect(!exists(beside(model, "cube.mtl")))
    }

    @Test func aPickedFolderAboveTheDocumentGivesItsFilesAndIsKept() async throws {
        let sandbox = try Sandbox()
        try cube(sandbox)
        let companions = AppModelCompanions(directories: sandbox.directories)
        let folder = AppDocumentAccess(directories: sandbox.directories).reference(to: sandbox.documents.appending(path: "Models", directoryHint: .isDirectory))
        let (model, document) = try await imported(sandbox, "Models/cube/cube.obj")

        #expect(await companions.fetch(model: model, document: document, folder: folder) == [])

        #expect(try text(beside(model, "cube.mtl")) == "newmtl a\nmap_Kd textures\\Wood.png\n")
        #expect(try text(beside(model, "textures/Wood.png")) == "wood")
        #expect(sandbox.bookmarks.keepsBookmark(of: folder))
        #expect(sandbox.bookmarks.activeAccesses == 0)

        // The folder's access is kept: the next load needs no picking.
        let (again, sameDocument) = try await imported(sandbox, "Models/cube/cube.obj")
        #expect(await companions.fetch(model: again, document: sameDocument) == [])
        #expect(try text(beside(again, "textures/Wood.png")) == "wood")
    }

    @Test func aFolderElsewhereStandsForTheDocuments() async throws {
        let sandbox = try Sandbox()
        try sandbox.document("Downloads/cube.obj", "mtllib cube.mtl\nmtllib gone.mtl\n")
        try sandbox.document("Models/cube.mtl", "newmtl a\n")
        let companions = AppModelCompanions(directories: sandbox.directories)
        let (model, document) = try await imported(sandbox, "Downloads/cube.obj")

        #expect(await companions.fetch(model: model, document: document, folder: reference(sandbox.documents.appending(path: "Models", directoryHint: .isDirectory))) == ["gone.mtl"])
        #expect(try text(beside(model, "cube.mtl")) == "newmtl a\n")
    }

    @Test func aNameTwoFilesShareWithoutRegardToCaseIsNotGuessed() async throws {
        let sandbox = try Sandbox()
        try sandbox.document("Models/cube.obj", "mtllib CUBE.mtl\n")
        try sandbox.document("Models/Cube.mtl", "a")
        try sandbox.document("Models/cube.mtl", "b")
        // A file system without regard to case holds one of them, which is then the only one.
        let count = names(sandbox.documents.appending(path: "Models")).count - 1
        let companions = AppModelCompanions(directories: sandbox.directories)
        let (model, document) = try await imported(sandbox, "Models/cube.obj")

        let missing = await companions.fetch(model: model, document: document, folder: reference(sandbox.documents.appending(path: "Models", directoryHint: .isDirectory)))

        #expect(missing == (count == 1 ? [] : ["CUBE.mtl"]))
    }

    @Test func theFolderOfADocumentIsToldByItsPath() throws {
        let sandbox = try Sandbox()
        let companions = AppModelCompanions(directories: sandbox.directories)

        let folder = try #require(companions.folderOf(document: reference(sandbox.documents.appending(path: "Models/cube.obj"))))

        #expect(plainPath(url(folder)) == plainPath(sandbox.documents.appending(path: "Models")))
        #expect(companions.folderOf(document: ExternalDocumentReference("https://example.com/cube.obj")) == nil)
    }
}
