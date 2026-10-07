import Foundation
@testable import StorageApple
import Testing

@Suite struct AppDirectoriesTests {
    @Test func theDirectoriesAreMadeAndOnlyTheNoBackupOneLeavesTheBackup() throws {
        let root = URL(filePath: NSTemporaryDirectory(), directoryHint: .isDirectory).appending(path: "storage-apple-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let support = root.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        let caches = root.appending(path: "Library/Caches", directoryHint: .isDirectory)

        let directories = try AppDirectories.make(support: support, caches: caches)

        #expect(plainPath(directories.files) == plainPath(support.appending(path: "orca-app")))
        #expect(plainPath(directories.noBackup) == plainPath(support.appending(path: "orca-app-nobackup")))
        #expect(plainPath(directories.cache) == plainPath(caches.appending(path: "orca-app")))
        #expect([directories.files, directories.noBackup, directories.cache].allSatisfy(exists))
        let excluded = { (url: URL) in try URL(filePath: url.path(percentEncoded: false)).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup }
        #expect(try excluded(directories.noBackup) == true)
        #expect(try excluded(directories.files) == false)

        // Made again at the next start, as live() does.
        #expect(try AppDirectories.make(support: support, caches: caches).noBackup == directories.noBackup)
    }
}
