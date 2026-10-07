import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppSceneFilesTests {
    private func scene(_ sandbox: Sandbox, _ path: String = "") -> URL {
        let root = sandbox.directories.noBackup.appending(path: "scene", directoryHint: .isDirectory)
        return path.isEmpty ? root : root.appending(path: path)
    }

    @Test func theFilesOfTheSceneLieInNoBackupScene() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let objects = plainPath(scene(sandbox, "objects"))

        #expect(files.plateDirectory().value == plainPath(scene(sandbox, "plate")))
        #expect(exists(scene(sandbox, "plate")))
        let mesh = URL(filePath: files.newObjectMesh().value)
        #expect(plainPath(mesh.deletingLastPathComponent()) == objects)
        #expect(mesh.pathExtension == "mesh")
        #expect(UUID(uuidString: mesh.deletingPathExtension().lastPathComponent) != nil)
        #expect(mesh.lastPathComponent == mesh.lastPathComponent.lowercased())
        for (prefix, made) in [("painted-", files.newPaintedMeshes()), ("cut-", files.newCutMeshes()), ("import-", files.newImportPrefix())] {
            let url = URL(filePath: made.value)
            #expect(plainPath(url.deletingLastPathComponent()) == objects)
            #expect(url.lastPathComponent.hasPrefix(prefix))
            #expect(!exists(url))
        }
        let toolpaths = URL(filePath: files.newToolpaths().value)
        #expect(plainPath(toolpaths.deletingLastPathComponent()) == plainPath(scene(sandbox, "toolpaths")))
        #expect(toolpaths.pathExtension == "toolpaths")
        #expect(files.svgPreview().value == scene(sandbox, "svg/preview.png").path(percentEncoded: false))
        let saved = URL(filePath: files.newSavedSvg(name: "logo/v2.svg").value)
        #expect(saved.lastPathComponent == "logo_v2.svg")
        #expect(saved.deletingLastPathComponent().lastPathComponent.hasPrefix("saved-"))
        #expect(exists(saved.deletingLastPathComponent()))
    }

    @Test func theSliceFilesLieBesideTheirToolpaths() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let toolpaths = ScenePath("/scene/toolpaths/a.toolpaths")

        #expect(files.wipeTowerMeshOf(toolpaths: toolpaths) == ScenePath("/scene/toolpaths/a.toolpaths.tower.mesh"))
        #expect(files.sliceInfoOf(toolpaths: toolpaths) == ScenePath("/scene/toolpaths/a.toolpaths.slice.json"))
        #expect(files.thumbnailOf(toolpaths: toolpaths, size: ThumbnailSize(width: 300, height: 300))
            == ScenePath("/scene/toolpaths/a.toolpaths.thumbnail-300x300.rgba"))
    }

    @Test func theMeshesOfAnImportGoWhenItsObjectsDidNotJoinThePlate() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let prefix = files.newImportPrefix()
        let name = URL(filePath: prefix.value).lastPathComponent
        let objects = scene(sandbox, "objects")
        try sandbox.file(objects, "\(name)-0.mesh", "mesh")
        try sandbox.file(objects, "\(name)-project/info.json", "{}")
        try sandbox.file(objects, "\(name)0.mesh", "another prefix")
        try sandbox.file(objects, "kept.mesh", "mesh")

        files.deleteImport(prefix: ScenePath(sandbox.documents.appending(path: name).path(percentEncoded: false)))
        #expect(names(objects).count == 4)

        files.deleteImport(prefix: prefix)
        #expect(names(objects) == ["\(name)0.mesh", "kept.mesh"])
    }

    @Test func anObjectMeshGoesOnlyFromTheObjectsFolder() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let mesh = files.newObjectMesh()
        try Data("mesh".utf8).write(to: URL(filePath: mesh.value))
        let elsewhere = try sandbox.document("cube.mesh", "mesh")
        let project = try sandbox.file(scene(sandbox, "objects"), "project-1/info.json", "{}")

        files.deleteObjectMesh(mesh: ScenePath(elsewhere.path(percentEncoded: false)))
        files.deleteObjectMesh(mesh: ScenePath(project.deletingLastPathComponent().path(percentEncoded: false)))
        files.deleteObjectMesh(mesh: mesh)

        #expect(exists(elsewhere))
        // A folder with files is no mesh File.delete() removes.
        #expect(exists(project))
        #expect(!exists(mesh.value))

        files.deleteAllObjectMeshes()
        #expect(names(scene(sandbox, "objects")).isEmpty)
    }

    @Test func everyToolpathsFileGoesButTheKeptSlicesWithTheirTowersAndInfo() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let kept = files.newToolpaths()
        let gone = files.newToolpaths()
        for path in [kept, files.wipeTowerMeshOf(toolpaths: kept), files.sliceInfoOf(toolpaths: kept), files.thumbnailOf(toolpaths: kept, size: ThumbnailSize(width: 32, height: 32)),
                     gone, files.wipeTowerMeshOf(toolpaths: gone), files.sliceInfoOf(toolpaths: gone)] {
            try Data("data".utf8).write(to: URL(filePath: path.value))
        }

        files.deleteToolpathsExcept(keep: [kept])

        let name = URL(filePath: kept.value).lastPathComponent
        #expect(names(scene(sandbox, "toolpaths")) == [name, "\(name).slice.json", "\(name).tower.mesh"].sorted())
    }

    @Test func aFilesSizeAndAPaintingAreReadWhileTheyAreThere() throws {
        let sandbox = try Sandbox()
        let files = AppSceneFiles(directories: sandbox.directories)
        let painting = try sandbox.file(scene(sandbox, "objects"), "painted-1-0.paint", "0 1 2")

        #expect(files.sizeOf(path: ScenePath(painting.path(percentEncoded: false))) == 5)
        #expect(files.sizeOf(path: ScenePath(painting.path(percentEncoded: false) + ".gone")) == 0)
        let reader = try #require(files.openPainting(path: ScenePath(painting.path(percentEncoded: false))))
        #expect(String(decoding: try reader.readToEnd() ?? Data(), as: UTF8.self) == "0 1 2")
        try reader.close()
        #expect(files.openPainting(path: ScenePath(painting.path(percentEncoded: false) + ".gone")) == nil)
        #expect(files.openPainting(path: ScenePath(scene(sandbox, "objects").path(percentEncoded: false))) == nil)
    }
}
