import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppBedFilesTests {
    @Test func aDocumentIsCopiedUnderItsNameIntoAFolderOfItsOwnInFilesBed() async throws {
        let sandbox = try Sandbox()
        let beds = AppBedFiles(directories: sandbox.directories)
        let texture = reference(try sandbox.document("Beds/texture.png", "png"))

        let first = try #require(await beds.keep(document: texture))
        let second = try #require(await beds.keep(document: texture))

        #expect(first != second)
        for path in [first, second] {
            let file = URL(filePath: path)
            #expect(file.lastPathComponent == "texture.png")
            #expect(plainPath(file.deletingLastPathComponent().deletingLastPathComponent()) == plainPath(sandbox.directories.files.appending(path: "bed")))
            #expect(try text(file) == "png")
        }
        #expect(beds.exists(path: first))
        #expect(beds.size(path: first) == 3)
        #expect(!beds.exists(path: first + ".gone"))
        #expect(beds.size(path: first + ".gone") == 0)
    }

    @Test func aDocumentThatCannotBeReadLeavesNothing() async throws {
        let sandbox = try Sandbox()
        let beds = AppBedFiles(directories: sandbox.directories)

        #expect(await beds.keep(document: reference(sandbox.documents.appending(path: "gone.stl"))) == nil)
        #expect(names(sandbox.directories.files.appending(path: "bed")).isEmpty)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }
}
