import CoreUI
import Foundation
import Testing
import UniformTypeIdentifiers

/// iOS: the files of a drop, which the 3D view opens as the Android version opens the URIs of a drop's items.
@Suite struct DroppedFilesTests {
    /// A file in a folder of its own, as another app's file lies.
    private func file(_ name: String, _ text: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "DroppedFilesTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data(text.utf8).write(to: file)
        return file
    }

    @Test func aFileThatMayBeReadInPlaceIsTheFileItself() async throws {
        let original = try file("cube.stl", "solid cube\nendsolid cube\n")
        let provider = NSItemProvider()
        provider.registerFileRepresentation(for: UTType(filenameExtension: "stl")!, openInPlace: true) { done in
            done(original, true, nil)
            return nil
        }
        let files = await DroppedFiles.load([provider])
        try #require(files.count == 1)
        // The system decides whether it is read in place: iOS 26 hands a test without an app a copy.
        let mayStay = await withCheckedContinuation { continuation in
            _ = provider.loadInPlaceFileRepresentation(forTypeIdentifier: UTType(filenameExtension: "stl")!.identifier) { _, inPlace, _ in
                continuation.resume(returning: inPlace)
            }
        }
        #expect((files[0].standardizedFileURL == original.standardizedFileURL) == mayStay)
        #expect(files[0].lastPathComponent == "cube.stl")
        #expect(try String(contentsOf: files[0], encoding: .utf8) == "solid cube\nendsolid cube\n")
    }

    @Test func aCopyHandedOverIsKeptUnderItsName() async throws {
        let handed = try file("box.obj", "v 0 0 0\n")
        let provider = NSItemProvider()
        provider.registerFileRepresentation(for: UTType(filenameExtension: "obj")!, openInPlace: false) { done in
            done(handed, false, nil)
            return nil
        }
        let files = await DroppedFiles.load([provider])
        try #require(files.count == 1)
        #expect(files[0].lastPathComponent == "box.obj")
        #expect(files[0] != handed)
        #expect(try String(contentsOf: files[0], encoding: .utf8) == "v 0 0 0\n")
    }

    @Test func aFileURLIsTheFileItNames() async throws {
        let named = try file("plate.3mf", "PK")
        let provider = NSItemProvider(object: named as NSURL)
        let files = await DroppedFiles.load([provider])
        #expect(files == [named])
    }

    @Test func textDraggedOutOfAFieldIsNoFile() async {
        let files = await DroppedFiles.load([NSItemProvider(object: "20 mm" as NSString)])
        #expect(files.isEmpty)
    }

    @Test func theItemsKeepTheirOrderAndOnesWithoutAFileAreLeftOut() async throws {
        let first = try file("a.stl", "solid a\n")
        let second = try file("b.stl", "solid b\n")
        let providers = [first, second].map { url in
            let provider = NSItemProvider()
            provider.registerFileRepresentation(for: UTType(filenameExtension: "stl")!, openInPlace: true) { done in
                done(url, true, nil)
                return nil
            }
            return provider
        }
        let files = await DroppedFiles.load([providers[0], NSItemProvider(), providers[1]])
        #expect(files.map(\.lastPathComponent) == ["a.stl", "b.stl"])
    }
}
