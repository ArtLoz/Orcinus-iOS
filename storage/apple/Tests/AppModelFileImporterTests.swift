import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppModelFileImporterTests {
    @Test func aPickedDocumentIsCopiedInUnderItsNameItsSourceRecordedAndFoundAgain() async throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let sources = AppModelSources(directories: sandbox.directories, documents: access)
        let importer = AppModelFileImporter(directories: sandbox.directories, sources: sources)
        let picked = try sandbox.document("Downloads/Benchy hull.stl", "solid benchy")
        let document = access.reference(to: picked)

        let outcome = await importer.importModel(reference: document)

        guard case .success(let success) = outcome else { Issue.record("\(outcome)"); return }
        #expect(success.model.displayName == "Benchy hull.stl")
        let copy = URL(filePath: success.model.path.value)
        #expect(copy.lastPathComponent == "Benchy hull.stl")
        let imports = sandbox.directories.files.appending(path: "imports")
        #expect(plainPath(copy.deletingLastPathComponent().deletingLastPathComponent()) == plainPath(imports))
        #expect(copy.deletingLastPathComponent().lastPathComponent.hasSuffix("-0"))
        #expect(try text(copy) == "solid benchy")
        #expect(!exists(copy.deletingLastPathComponent().appending(path: ".import.part")))

        // "Reload from disk" finds the document of the copy, which the app keeps its access to.
        #expect(sources.documentOf(file: success.model.path.value) == document)
        #expect(sandbox.bookmarks.holders(of: document) == ["model_sources"])
        #expect(sandbox.bookmarks.keepsBookmark(of: document))
        #expect(!sources.isFile(file: success.model.path.value))
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func documentsPickedTogetherStayApartAndTheImportBeforeGoes() async throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)
        let first = reference(try sandbox.document("a/part.stl", "first"))
        let second = reference(try sandbox.document("b/part.stl", "second"))

        let outcomes = await importer.importModels(references: [first, second])

        let paths = outcomes.compactMap { outcome -> String? in
            guard case .success(let success) = outcome else { return nil }
            return success.model.path.value
        }
        #expect(paths.count == 2)
        #expect(Set(paths).count == 2)
        #expect(try paths.map(text) == ["first", "second"])
        #expect(paths.map { URL(filePath: $0).lastPathComponent } == ["part.stl", "part.stl"])

        let next = await importer.importModel(reference: first)
        guard case .success(let latest) = next else { Issue.record("\(next)"); return }
        #expect(paths.allSatisfy { !exists($0) })
        #expect(exists(latest.model.path.value))
        #expect(names(sandbox.directories.files.appending(path: "imports")).count == 1)
    }

    @Test func anEmptyDocumentIsRefused() async throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)
        let document = reference(try sandbox.document("empty.stl", ""))

        let outcome = await importer.importModel(reference: document)

        #expect(outcome == .failure(.init(code: .emptyFile, message: "The selected model file is empty")))
        let folder = try #require(names(sandbox.directories.files.appending(path: "imports")).first)
        #expect(names(sandbox.directories.files.appending(path: "imports/\(folder)")).isEmpty)
    }

    @Test func aDocumentLargerThan512MBIsRefusedBeforeItIsRead() async throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)
        // A sparse file: its size says it all.
        let file = try sandbox.document("huge.stl", "")
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 512 * 1024 * 1024 + 1)
        try handle.close()

        let outcome = await importer.importModel(reference: reference(file))

        #expect(outcome == .failure(.init(code: .fileTooLarge, message: "The model file is larger than 512 MB")))
    }

    @Test func aDocumentThatCannotBeReadFails() async throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)

        let gone = await importer.importModel(reference: reference(sandbox.documents.appending(path: "gone.stl")))
        let foreign = await importer.importModel(reference: ExternalDocumentReference("content://provider/document/7"))

        guard case .failure(let failure) = gone else { Issue.record("\(gone)"); return }
        #expect(failure.code == .readFailed)
        #expect(!failure.message.isEmpty)
        guard case .failure(let other) = foreign else { Issue.record("\(foreign)"); return }
        #expect(other.code == .readFailed)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func aNameIsMadeAFileNameOfAtMost255BytesThatKeepsItsExtension() throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)

        // An iOS name has 255 bytes at most, so only a provider's display name reaches the cut.
        let long = importer.toFileName(String(repeating: "я", count: 150) + ".stl")
        #expect(long == String(repeating: "я", count: 125) + ".stl")
        #expect(long.utf8.count == 254)
        #expect(importer.toFileName("plates/a.stl") == "plates_a.stl")
        #expect(importer.toFileName("..") == "model.stl")
        #expect(importer.toFileName(".import.part") == "model.stl")
        #expect(importer.toFileName("README") == "README")
    }

    @Test func aDisplayNameLosesItsControlCharactersAndWhatPasses200Units() throws {
        let sandbox = try Sandbox()
        let importer = AppModelFileImporter(directories: sandbox.directories)

        #expect(importer.safeDisplayName("a\u{0}b\u{7F}c\u{85}d\te.stl") == "abcde.stl")
        #expect(importer.safeDisplayName(" \n ") == "model.stl")
        #expect(importer.safeDisplayName(String(repeating: "x", count: 300)).count == 200)
    }
}
