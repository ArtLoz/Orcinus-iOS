import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppModelSourcesTests {
    /// A clock that ticks once a reading.
    private final class Clock: @unchecked Sendable {
        private let time = NSLock()
        private var now: Int64 = 1_000

        func tick() -> Int64 {
            time.withLock {
                now += 1
                return now
            }
        }
    }

    @Test func theDocumentOfACopyIsRecordedAsAndroidWritesIt() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let sources = AppModelSources(directories: sandbox.directories, documents: access, now: { 1_790_000_000_000 })
        let document = reference(try sandbox.document("cube.stl", "solid"))
        let copy = sandbox.directories.files.appending(path: "imports/batch-0/cube.stl").path(percentEncoded: false)

        sources.record(file: copy, document: document)

        #expect(sources.documentOf(file: copy) == document)
        #expect(sources.documentOf(file: "/elsewhere/cube.stl") == nil)
        #expect(sandbox.bookmarks.holders(of: document) == ["model_sources"])
        let store = sandbox.directories.noBackup.appending(path: "model_sources.json")
        let kept = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store)) as? [String: String])
        #expect(kept == [copy: "1790000000000\n\(document.value)"])
    }

    @Test func theLatestHundredCopiesAreKeptAndADocumentLeavesWithItsLastCopy() throws {
        let sandbox = try Sandbox()
        let access = AppDocumentAccess(directories: sandbox.directories)
        let clock = Clock()
        let sources = AppModelSources(directories: sandbox.directories, documents: access, now: { clock.tick() })
        let shared = reference(try sandbox.document("shared.stl", "solid"))
        let alone = reference(try sandbox.document("alone.stl", "solid"))

        sources.record(file: "/copies/first.stl", document: alone)
        sources.record(file: "/copies/second.stl", document: shared)
        for index in 0..<98 {
            sources.record(file: "/copies/other-\(index).stl", document: reference(sandbox.documents.appending(path: "other-\(index).stl")))
        }
        sources.record(file: "/copies/latest.stl", document: shared)

        // The oldest copy went, and its document with it; the shared one stays with its latest copy.
        #expect(sources.documentOf(file: "/copies/first.stl") == nil)
        #expect(sandbox.bookmarks.holders(of: alone).isEmpty)
        #expect(sources.documentOf(file: "/copies/second.stl") == shared)
        #expect(sources.documentOf(file: "/copies/latest.stl") == shared)
        #expect(sandbox.bookmarks.holders(of: shared) == ["model_sources"])

        sources.record(file: "/copies/newer.stl", document: alone)
        // The second copy went now, but the latest copy still holds its document.
        #expect(sources.documentOf(file: "/copies/second.stl") == nil)
        #expect(sandbox.bookmarks.holders(of: shared) == ["model_sources"])
    }

    @Test func aFileOfTheDeviceIsReadAsItIsButACopyOfTheAppIsNot() throws {
        let sandbox = try Sandbox()
        let sources = AppModelSources(directories: sandbox.directories, documents: AppDocumentAccess(directories: sandbox.directories))
        let device = try sandbox.document("handy/cube.stl", "solid")
        let copy = try sandbox.file(sandbox.directories.files, "imports/batch-0/cube.stl", "solid")

        #expect(sources.isFile(file: device.path(percentEncoded: false)))
        #expect(!sources.isFile(file: copy.path(percentEncoded: false)))
        #expect(!sources.isFile(file: sandbox.documents.appending(path: "gone.stl").path(percentEncoded: false)))
        #expect(!sources.isFile(file: "handy/cube.stl"))
        #expect(!sources.isFile(file: sandbox.documents.path(percentEncoded: false)))
    }
}
