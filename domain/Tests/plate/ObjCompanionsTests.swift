// Port of :domain plate/ObjCompanionsTest.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import StorageAPI
import Testing

@Suite struct ObjCompanionsTests {
    private let obj = "# cube\nmtllib cube.mtl\n  mtllib\tsub/more.mtl\nv 0 0 0\nmtllib never.mtl"
    private let mtl = "newmtl Red\nmap_Kd -s 1 1 1 Textures\\Tex.PNG\r\nnewmtl Blue\n  map_Kd blue.png\nnewmtl Green\nmap_Kd green.png\nnewmtl Green\nKd 0 1 0\n"

    @Test func theObjFilesMtlFilesAndTheirTexturesAreReadAsObjparseReadsThem() throws {
        // The last line has no end, and objparse() does not read it.
        #expect(try ObjCompanions.materialLibraries(InputStream(data: Data(obj.utf8))) == ["cube.mtl", "sub/more.mtl"])
        // Green defined anew has no texture.
        #expect(try ObjCompanions.textures(InputStream(data: Data(mtl.utf8))) == ["Textures\\Tex.PNG", "blue.png"])
    }

    @Test func mtlParseTextureNameSkipsTheOptionsBeforeTheTexture() {
        #expect(ObjCompanions.textureName("-o 0.5 -0.5 tex.png") == "tex.png")
        #expect(ObjCompanions.textureName("-bm 0.3 -mm 0 1 bump map.png ") == "bump map.png")
        #expect(ObjCompanions.textureName("-s 1 1 1 1.png") == "1.png")
        // An option it does not know, or one without its numbers, keeps the whole value.
        #expect(ObjCompanions.textureName(" -unknown x.png") == "-unknown x.png")
        #expect(ObjCompanions.textureName("-s abc t.png") == "-s abc t.png")
    }

    @Test func aPathThatLeavesTheFolderOrStartsAtARootNamesNoNeighbour() {
        #expect(ObjCompanions.texturePath("./textures\\a.png") == ["textures", "a.png"])
        #expect(ObjCompanions.texturePath("textures/../a.png") == ["a.png"])
        #expect(ObjCompanions.texturePath("../a.png") == nil)
        #expect(ObjCompanions.texturePath("C:\\Users\\me\\a.png") == nil)
        #expect(ObjCompanions.materialPath("/sdcard/cube.mtl") == nil)
    }

    @Test func anObjFileUnzippedFromAnArchiveTakesItsMtlFileAndTextureWithIt() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        // Kotlin's test writes a ZIP file with java.util.zip, which Foundation has no counterpart of.
        let archive = MemoryZipFile(entries: [
            MemoryZipFile.Entry(name: "model/cube.obj", text: "mtllib cube.mtl\nusemtl Red\n"),
            MemoryZipFile.Entry(name: "model/cube.mtl", text: mtl),
            MemoryZipFile.Entry(name: "model/textures/tex.png", text: "png"),
            MemoryZipFile.Entry(name: "model/BLUE.png", text: "blue"),
            MemoryZipFile.Entry(name: "other/cube.mtl", text: "newmtl Other\n"),
        ])
        let folder = root.appending(path: "unzipped")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: "cube.obj")
        try write("mtllib cube.mtl\nusemtl Red\n", copy)
        let missing = try ObjCompanions.complete(copy, ObjCompanions.fromZip(archive, "model/cube.obj"))
        #expect(missing == [])
        #expect(try read(folder.appending(path: "cube.mtl")) == mtl)
        // The texture where the MTL file names it, which load_obj() finds as it is named.
        #expect(try read(folder.appending(path: "Textures/Tex.PNG")) == "png")
        #expect(try read(folder.appending(path: "blue.png")) == "blue")
        #expect(ObjCompanions.resolve(folder, ["textures", "tex.png"]) != nil)
    }

    @Test func theFilesNotFoundAreNamedAsTheFilesNameThem() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appending(path: "cube.obj")
        try write(obj, copy)
        #expect(try ObjCompanions.complete(copy) { _, _ in } == ["cube.mtl", "sub/more.mtl"])
        // The MTL file is there, and of its textures the one beside it in another case.
        try write(mtl, folder.appending(path: "cube.mtl"))
        try write("blue", folder.appending(path: "BLUE.PNG"))
        #expect(try ObjCompanions.complete(copy) { _, _ in } == ["Textures\\Tex.PNG", "sub/more.mtl"])
    }

    @Test func aLoadWaitsForTheFolderTheUserGrantsAndGoesOnWithoutOne() async throws {
        let repository = MemoryPlateRepository()
        let companions = RecordingCompanions()
        let prompt = ObjCompanionsPrompt(companions: companions, repository: repository)
        let document = ExternalDocumentReference("content://cube.obj")

        // Another model asks nothing.
        await prompt.complete(ModelPath("/imports/cube.stl"), "cube.stl", document)
        #expect(companions.fetched.isEmpty)

        let granted = Task { await prompt.complete(ModelPath("/imports/cube.obj"), "cube.obj", document) }
        let question = try await repository.state.first { $0.objFolder != nil }.objFolder
        #expect(question?.name == "cube.obj")
        #expect(question?.missing == ["cube.mtl"])
        #expect(question?.folder == ExternalDocumentReference("content://folder"))
        prompt.answer(ExternalDocumentReference("content://tree"))
        await granted.value
        #expect(repository.state.value.objFolder == nil)
        #expect(companions.fetched == [nil, ExternalDocumentReference("content://tree")])

        let skipped = Task { await prompt.complete(ModelPath("/imports/cube.obj"), "cube.obj", document) }
        _ = try await repository.state.first { $0.objFolder != nil }
        prompt.answer(nil)
        await skipped.value
        #expect(companions.fetched == [nil, ExternalDocumentReference("content://tree"), nil])
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "obj-companions-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func write(_ text: String, _ file: URL) throws { try Data(text.utf8).write(to: file) }

    private func read(_ file: URL) throws -> String { String(decoding: try Data(contentsOf: file), as: UTF8.self) }
}

/// An archive of text files kept in memory.
private struct MemoryZipFile: ZipFile {
    struct Entry: ZipEntry {
        let name: String
        let text: String
        var isDirectory: Bool { name.hasSuffix("/") }
    }

    let entries: [Entry]

    func copy(_ entry: Entry, to output: FileHandle) throws { try output.write(contentsOf: Data(entry.text.utf8)) }
}

/// Kotlin's `object : ModelCompanions` of the test, which keeps the folders it fetched from.
private final class RecordingCompanions: ModelCompanions, @unchecked Sendable {
    var fetched: [ExternalDocumentReference?] = []

    func fetch(model: ModelPath, document: ExternalDocumentReference) async -> [String] {
        fetched.append(nil)
        return ["cube.mtl"]
    }

    func fetch(model: ModelPath, document: ExternalDocumentReference, folder: ExternalDocumentReference) async -> [String] {
        fetched.append(folder)
        return []
    }

    func folderOf(document: ExternalDocumentReference) -> ExternalDocumentReference? { ExternalDocumentReference("content://folder") }
}

private final class MemoryPlateRepository: PlateRepository, @unchecked Sendable {
    let state = StateFlow(PlateState())

    func update(_ transform: (inout PlateState) -> Void) {
        state.update(transform)
    }
}
