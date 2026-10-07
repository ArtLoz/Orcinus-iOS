import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppDocumentAccessTests {
    @Test func aDocumentIsKeptWithItsBookmarkUntilItsLastHolderLetsItGo() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let document = reference(try sandbox.document("Cube.3mf", "project"))

        access.keep(document: document, holder: "recent_projects")
        access.keep(document: document, holder: "model_sources")
        access.keep(document: document, holder: "model_sources")
        #expect(sandbox.bookmarks.holders(of: document) == ["recent_projects", "model_sources"])
        #expect(sandbox.bookmarks.keepsBookmark(of: document))

        // The store is a file of noBackup, by the document's URL.
        let store = sandbox.directories.noBackup.appending(path: "document_holders.json")
        let kept = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store)) as? [String: [String: Any]])
        #expect(kept[document.value]?["holders"] as? [String] == ["recent_projects", "model_sources"])
        #expect(kept[document.value]?["bookmark"] is String)

        access.release(document: document, holder: "recent_projects")
        #expect(sandbox.bookmarks.holders(of: document) == ["model_sources"])
        #expect(sandbox.bookmarks.keepsBookmark(of: document))

        access.release(document: document, holder: "model_sources")
        #expect(sandbox.bookmarks.holders(of: document).isEmpty)
        #expect(!sandbox.bookmarks.keepsBookmark(of: document))
        let left = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store)) as? [String: Any])
        #expect(left.isEmpty)
    }

    @Test func aDocumentThatIsNoFileIsNotKept() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let document = ExternalDocumentReference("content://com.android.providers.downloads.documents/document/42")

        access.keep(document: document, holder: "recent_projects")

        #expect(sandbox.bookmarks.holders(of: document).isEmpty)
        #expect(access.describe(document: document) == nil)
        #expect(access.open(document: document) == nil)
    }

    @Test func aDocumentTheAppCannotReachIsHeldWithoutABookmark() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let document = reference(sandbox.documents.appending(path: "Gone.3mf"))

        access.keep(document: document, holder: "recent_projects")

        #expect(sandbox.bookmarks.holders(of: document) == ["recent_projects"])
        #expect(!sandbox.bookmarks.keepsBookmark(of: document))
    }

    @Test func describesTheNameAndTheLastChangeInMilliseconds() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let file = try sandbox.document("Prints/Benchy hull.3mf", "project")
        let changed = Date(timeIntervalSince1970: 1_790_000_000.125)
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: file.path(percentEncoded: false))

        let description = try #require(access.describe(document: reference(file)))

        #expect(description.name == "Benchy hull.3mf")
        #expect(description.modified == 1_790_000_000_125)
    }

    @Test func aDocumentThatIsGoneHasNoDescription() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let file = try sandbox.document("Cube.3mf", "project")
        try FileManager.default.removeItem(at: file)

        #expect(access.describe(document: reference(file)) == nil)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func aKeptDocumentIsFoundByItsBookmarkWhereverItWent() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let file = try sandbox.document("Cube.3mf", "project")
        let document = reference(file)
        access.keep(document: document, holder: "recent_projects")

        try FileManager.default.moveItem(at: file, to: sandbox.documents.appending(path: "Renamed cube.3mf"))

        #expect(access.describe(document: document)?.name == "Renamed cube.3mf")
        let stream = try #require(access.open(document: document))
        stream.open()
        #expect(String(decoding: readAll(stream), as: UTF8.self) == "project")
        stream.close()
    }

    @Test func theStreamKeepsTheAccessUntilItIsClosed() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let content = String(repeating: "solid cube\n", count: 1000)
        let document = reference(try sandbox.document("cube.stl", content))

        let stream = try #require(access.open(document: document))
        #expect(sandbox.bookmarks.activeAccesses == 1)
        stream.open()
        #expect(stream.streamStatus == .open)
        #expect(stream.hasBytesAvailable)
        #expect(String(decoding: readAll(stream), as: UTF8.self) == content)
        #expect(sandbox.bookmarks.activeAccesses == 1)

        stream.close()
        #expect(sandbox.bookmarks.activeAccesses == 0)
        #expect(stream.streamStatus == .closed)
        // Closing again stops nothing more.
        stream.close()
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func aStreamReadsWithoutOpenAsAJavaStreamDoes() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let document = reference(try sandbox.document("cube.stl", "solid"))

        let stream = try #require(access.open(document: document))

        #expect(String(decoding: readAll(stream), as: UTF8.self) == "solid")
        stream.close()
    }

    @Test func aStreamThatGoesUnclosedStopsTheAccess() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let document = reference(try sandbox.document("cube.stl", "solid"))

        do {
            let stream = try #require(access.open(document: document))
            stream.open()
            withExtendedLifetime(stream) {
                #expect(sandbox.bookmarks.activeAccesses == 1)
            }
        }

        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func aDocumentThatIsGoneOrAFolderDoesNotOpen() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)

        #expect(access.open(document: reference(sandbox.documents.appending(path: "gone.stl"))) == nil)
        #expect(access.open(document: reference(sandbox.documents)) == nil)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func theSystemsURLIsReachedForTheRestOfTheRunAndKeptAcrossStartsByKeep() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let picked = try sandbox.document("Picked.3mf", "project")

        let document = access.reference(to: picked)
        #expect(document.value == picked.absoluteString)
        try FileManager.default.moveItem(at: picked, to: sandbox.documents.appending(path: "Moved.3mf"))

        // This run's bookmark follows the document.
        #expect(access.describe(document: document)?.name == "Moved.3mf")
        access.keep(document: document, holder: "recent_projects")
        #expect(sandbox.bookmarks.keepsBookmark(of: document))
    }
}
