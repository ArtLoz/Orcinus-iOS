import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppFileShareTests {
    @Test func theFileIsOfferedAsACopyInTheSharedCacheUnderItsName() async throws {
        let sandbox = try Sandbox()
        let share: FileShare = AppFileShare(directories: sandbox.directories).port
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", "G28\n")

        let shared = try #require(await share(gcode.path(percentEncoded: false), "Benchy_PLA_1h2m.gcode"))

        let copy = sandbox.directories.cache.appending(path: "shared/Benchy_PLA_1h2m.gcode")
        #expect(url(shared).isFileURL)
        #expect(url(shared).path(percentEncoded: false) == copy.path(percentEncoded: false))
        #expect(try text(copy) == "G28\n")
    }

    @Test func onlyTheLatestSharedFileIsKept() async throws {
        let sandbox = try Sandbox()
        let share = AppFileShare(directories: sandbox.directories)
        let project = try sandbox.file(sandbox.directories.noBackup, "scene/objects/import-1-project.3mf", "project")
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", "G28\n")

        _ = try #require(await share.shareable(path: project.path(percentEncoded: false), name: "Cube.3mf"))
        _ = try #require(await share.shareable(path: gcode.path(percentEncoded: false), name: "Cube.gcode"))

        #expect(names(sandbox.directories.cache.appending(path: "shared")) == ["Cube.gcode"])
    }

    @Test func aSlashIsNoFolderAndABlankNameIsTheFiles() async throws {
        let sandbox = try Sandbox()
        let share = AppFileShare(directories: sandbox.directories)
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", "G28\n")

        let slashed = try #require(await share.shareable(path: gcode.path(percentEncoded: false), name: "a/b.gcode"))
        #expect(url(slashed).lastPathComponent == "a_b.gcode")
        let blank = try #require(await share.shareable(path: gcode.path(percentEncoded: false), name: "  "))
        #expect(url(blank).lastPathComponent == "plate.gcode")
    }

    @Test func aFileThatIsGoneIsNotOffered() async throws {
        let sandbox = try Sandbox()
        let share = AppFileShare(directories: sandbox.directories)

        #expect(await share.shareable(path: sandbox.directories.files.appending(path: "gone.gcode").path(percentEncoded: false), name: "gone.gcode") == nil)
        #expect(await share.shareable(path: sandbox.directories.files.path(percentEncoded: false), name: "folder") == nil)
    }
}
