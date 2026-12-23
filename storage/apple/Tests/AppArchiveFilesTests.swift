import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppArchiveFilesTests {
    /// The files of an archive, by path.
    private typealias Files = [(path: String, contents: String)]

    /// A folder of [files] to zip, outside the app's directories.
    private func folder(_ sandbox: Sandbox, _ files: Files) throws -> URL {
        let folder = sandbox.root.appending(path: "zip-\(UUID().uuidString)", directoryHint: .isDirectory)
        for file in files { try sandbox.file(folder, file.path, file.contents) }
        return folder
    }

    /// An archive of the user named [name] that /usr/bin/zip makes of [files], with [options].
    private func zipped(_ sandbox: Sandbox, _ name: String, _ files: Files, options: [String] = []) throws -> ExternalDocumentReference {
        let source = try folder(sandbox, files)
        let archive = sandbox.documents.appending(path: name)
        try runZip(options + ["-r", archive.path(percentEncoded: false), "."], in: source)
        return reference(archive)
    }

    private func crafted(_ sandbox: Sandbox, _ name: String, _ items: [ZipBuilder.Item], prefix: [UInt8] = []) throws -> ExternalDocumentReference {
        reference(try sandbox.document(name, data: ZipBuilder.archive(items, prefix: prefix)))
    }

    private func failedToLoad(_ name: String) -> ArchiveExtraction {
        .failure(.init(message: OrcaText(msgid: "Loading of a ZIP archive on path %1% has failed.", args: [name])))
    }

    @Test(.enabled(if: zipRuns)) func theFilesWithAnExtensionAreListedByPathButMacOSsHiddenOnes() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let archive = try zipped(sandbox, "Models.zip", [
            ("b.stl", "solid b"),
            ("parts/c.obj", "o c"),
            ("README", "read me"),
            ("__MACOSX/parts/._c.obj", "resource fork"),
            ("a.3mf", "project a"),
            ("parts/foo..bar.step", "step"),
        ])

        let entries = try #require(await archives.entries(archive: archive))

        #expect(entries == [
            ArchiveEntry(path: "a.3mf", size: 9),
            ArchiveEntry(path: "b.stl", size: 7),
            ArchiveEntry(path: "parts/c.obj", size: 3),
            ArchiveEntry(path: "parts/foo..bar.step", size: 4),
        ])
        #expect(exists(sandbox.directories.cache.appending(path: "archive.zip")))
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test(.enabled(if: zipRuns)) func storedAndDeflatedFilesAreUnzippedUnderTheirNamesNumberedWhenTakenTwice() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let gcode = (0..<120_000).map { "G1 X\($0 % 200) Y\($0 % 180) E\($0)" }.joined(separator: "\n")
        let source = try folder(sandbox, [("a/part.stl", "solid a"), ("b/part.stl", "solid bb"), ("big.gcode", gcode)])
        let archive = sandbox.documents.appending(path: "Parts.zip")
        try runZip(["-0", archive.path(percentEncoded: false), "a/part.stl"], in: source)
        try runZip([archive.path(percentEncoded: false), "b/part.stl", "big.gcode"], in: source)
        let entries = try #require(await archives.entries(archive: reference(archive)))
        #expect(entries.map(\.path) == ["a/part.stl", "b/part.stl", "big.gcode"])

        let extraction = await archives.extract(archive: reference(archive), entries: entries + [ArchiveEntry(path: "a/part.stl", size: 1)])

        guard case .success(let success) = extraction else { Issue.record("\(extraction)"); return }
        let unzipped = sandbox.directories.files.appending(path: "unzipped")
        #expect(success.files.map(\.value) == ["part.stl", "part(1).stl", "big.gcode"].map { unzipped.appending(path: $0).path(percentEncoded: false) })
        #expect(try success.files.map { try text($0.value) } == ["solid a", "solid bb", gcode])

        // The files unzipped before go.
        let again = await archives.extract(archive: reference(archive), entries: [entries[1]])
        #expect(again == .success(.init(files: [ModelPath(unzipped.appending(path: "part.stl").path(percentEncoded: false))])))
        #expect(names(unzipped) == ["part.stl"])
        #expect(try text(unzipped.appending(path: "part.stl")) == "solid bb")
    }

    @Test func anObjFileIsUnzippedWithTheFilesItNames() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let archive = try crafted(sandbox, "Textured.zip", [
            ZipBuilder.Item("cube/cube.obj", Array("mtllib cube.mtl\nv 0 0 0\n".utf8)),
            ZipBuilder.Item("cube/Cube.mtl", Array("newmtl a\nmap_Kd wood.png\n".utf8)),
            ZipBuilder.Item("cube/wood.png", Array("wood".utf8)),
            ZipBuilder.Item("wood.png", Array("another".utf8)),
            ZipBuilder.Item("plain/cube.obj", Array("v 0 0 0\n".utf8)),
        ])

        let extraction = await archives.extract(archive: archive, entries: [ArchiveEntry(path: "cube/cube.obj", size: 24), ArchiveEntry(path: "plain/cube.obj", size: 8)])

        guard case .success(let success) = extraction else { Issue.record("\(extraction)"); return }
        let unzipped = sandbox.directories.files.appending(path: "unzipped")
        #expect(success.files.map(\.value) == ["obj-0/cube.obj", "cube.obj"].map { unzipped.appending(path: $0).path(percentEncoded: false) })
        #expect(names(unzipped) == ["cube.obj", "obj-0"])
        #expect(names(unzipped.appending(path: "obj-0")) == ["cube.mtl", "cube.obj", "wood.png"])
        #expect(try text(unzipped.appending(path: "obj-0/wood.png")) == "wood")
    }

    @Test(.enabled(if: zipRuns)) func zip64SizesAndOffsetsAreRead() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let archive = try zipped(sandbox, "Zip64.zip", [("cube.stl", "solid cube"), ("parts/wheel.obj", String(repeating: "v 1 2 3\n", count: 5000))], options: ["-fz"])

        let entries = try #require(await archives.entries(archive: archive))
        #expect(entries == [ArchiveEntry(path: "cube.stl", size: 10), ArchiveEntry(path: "parts/wheel.obj", size: 40000)])
        let extraction = await archives.extract(archive: archive, entries: entries)

        guard case .success(let success) = extraction else { Issue.record("\(extraction)"); return }
        #expect(try success.files.map { try text($0.value) } == ["solid cube", String(repeating: "v 1 2 3\n", count: 5000)])
    }

    @Test(.enabled(if: zipRuns)) func anArchiveWithANameLeadingOutOfItsFolderIsRefused() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let source = try folder(sandbox, [("inner/cube.stl", "solid"), ("evil.stl", "evil")])
        let archive = sandbox.documents.appending(path: "Escape.zip")
        try runZip([archive.path(percentEncoded: false), "cube.stl", "../evil.stl"], in: source.appending(path: "inner"))
        let fromRoot = try crafted(sandbox, "Root.zip", [ZipBuilder.Item("cube.stl", Array("solid".utf8)), ZipBuilder.Item("/etc/evil.stl", Array("evil".utf8))])
        let within = try crafted(sandbox, "Within.zip", [ZipBuilder.Item("parts/../../evil.stl", Array("evil".utf8))])

        #expect(await archives.entries(archive: reference(archive)) == nil)
        #expect(await archives.entries(archive: fromRoot) == nil)
        #expect(await archives.entries(archive: within) == nil)
        let extraction = await archives.extract(archive: reference(archive), entries: [ArchiveEntry(path: "cube.stl", size: 5)])
        #expect(extraction == failedToLoad("Escape.zip"))
        #expect(names(sandbox.directories.files.appending(path: "unzipped")).isEmpty)
        #expect(!exists(source.deletingLastPathComponent().appending(path: "evil.stl")))
    }

    @Test func anArchiveZipFileDoesNotOpenIsRefused() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let encrypted = try crafted(sandbox, "Encrypted.zip", [ZipBuilder.Item("cube.stl", Array("solid".utf8), flags: 1)])
        let bzip2 = try crafted(sandbox, "Bzip2.zip", [ZipBuilder.Item("cube.stl", Array("solid".utf8), method: 12)])
        let notUTF8 = try crafted(sandbox, "Cp866.zip", [ZipBuilder.Item(bytes: [0x8F, 0xE0, 0xA8, 0x2E, 0x73, 0x74, 0x6C], Array("solid".utf8))])
        let notZip = reference(try sandbox.document("NotZip.zip", "PK but not a zip"))

        for archive in [encrypted, bzip2, notUTF8, notZip] {
            #expect(await archives.entries(archive: archive) == nil)
        }
        #expect(await archives.entries(archive: reference(sandbox.documents.appending(path: "Gone.zip"))) == nil)
        #expect(await archives.extract(archive: notZip, entries: []) == failedToLoad("NotZip.zip"))
        #expect(await archives.extract(archive: reference(sandbox.documents.appending(path: "Gone.zip")), entries: []) == failedToLoad("Gone.zip"))
    }

    @Test func damagedDataFailsToUnzipWithWhatWentWrong() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let content = Data(String(repeating: "solid damaged\n", count: 2000).utf8)
        let deflated = Array(try (content as NSData).compressed(using: .zlib) as Data)
        let archive = try crafted(sandbox, "Damaged.zip", [
            ZipBuilder.Item("good.stl", deflated, method: 8, size: UInt32(content.count)),
            ZipBuilder.Item("invalid.stl", [UInt8](repeating: 0xFF, count: 4096), method: 8, size: 100),
            ZipBuilder.Item("cut.stl", Array(deflated.prefix(deflated.count / 2)), method: 8, size: UInt32(content.count)),
        ])
        let unzipped = sandbox.directories.files.appending(path: "unzipped")

        let good = await archives.extract(archive: archive, entries: [ArchiveEntry(path: "good.stl", size: Int64(content.count))])
        let invalid = await archives.extract(archive: archive, entries: [ArchiveEntry(path: "invalid.stl", size: 100)])
        let cut = await archives.extract(archive: archive, entries: [ArchiveEntry(path: "cut.stl", size: Int64(content.count))])

        #expect(good == .success(.init(files: [ModelPath(unzipped.appending(path: "good.stl").path(percentEncoded: false))])))
        let invalidTarget = unzipped.appending(path: "invalid.stl").path(percentEncoded: false)
        #expect(invalid == .failure(.init(message: OrcaText(msgid: "Failed to unzip file to %1%: %2%", args: [invalidTarget, "Invalid ZLIB data format"]))))
        let cutTarget = unzipped.appending(path: "cut.stl").path(percentEncoded: false)
        #expect(cut == .failure(.init(message: OrcaText(msgid: "Failed to unzip file to %1%: %2%", args: [cutTarget, "Unexpected end of ZLIB input stream"]))))
    }

    @Test func aTinyDeflatedFileIsUnzipped() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let tiny = Data("solid".utf8)
        let deflated = Array(try (tiny as NSData).compressed(using: .zlib) as Data)
        let archive = try crafted(sandbox, "Tiny.zip", [ZipBuilder.Item("tiny.stl", deflated, method: 8, size: UInt32(tiny.count))])

        let extraction = await archives.extract(archive: archive, entries: [ArchiveEntry(path: "tiny.stl", size: 5)])

        guard case .success(let success) = extraction else { Issue.record("\(extraction)"); return }
        #expect(try text(success.files[0].value) == "solid")
    }

    @Test(.enabled(if: zipRuns)) func anArchiveAfterAStubIsReadAsZipFileReadsIt() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let source = try folder(sandbox, [("cube.stl", "solid cube")])
        let plain = sandbox.root.appending(path: "plain.zip")
        try runZip([plain.path(percentEncoded: false), "cube.stl"], in: source)
        let stub = Data(repeating: 0x90, count: 1000)
        let archive = reference(try sandbox.document("SelfExtracting.zip", data: stub + Data(contentsOf: plain)))

        let entries = try #require(await archives.entries(archive: archive))
        #expect(entries == [ArchiveEntry(path: "cube.stl", size: 10)])
        let extraction = await archives.extract(archive: archive, entries: entries)

        guard case .success(let success) = extraction else { Issue.record("\(extraction)"); return }
        #expect(try text(success.files[0].value) == "solid cube")
    }

    @Test func aBackslashOfWindowsIsASlashAndTheFileUnzipsUnderItsLastName() async throws {
        let sandbox = try Sandbox()
        let archives = AppArchiveFiles(directories: sandbox.directories)
        let archive = try crafted(sandbox, "Windows.zip", [ZipBuilder.Item("parts\\wheel.stl", Array("solid".utf8))])

        let entries = try #require(await archives.entries(archive: archive))
        #expect(entries == [ArchiveEntry(path: "parts/wheel.stl", size: 5)])
        let extraction = await archives.extract(archive: archive, entries: entries)

        let unzipped = sandbox.directories.files.appending(path: "unzipped")
        #expect(extraction == .success(.init(files: [ModelPath(unzipped.appending(path: "wheel.stl").path(percentEncoded: false))])))
    }
}
