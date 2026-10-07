import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppConfigFilesTests {
    @Test func aPickedConfigIsCopiedInUnderASafeVersionOfItsName() async throws {
        let sandbox = try Sandbox()
        let configs = AppConfigFiles(directories: sandbox.directories)
        let picked = reference(try sandbox.document("Configs/My printer #2 (0.4)@home.orca_printer", "{}"))

        let path = try #require(await configs.copyIn(reference: picked))

        #expect(path == sandbox.directories.noBackup.appending(path: "configs/My printer _2 (0.4)@home.orca_printer").path(percentEncoded: false))
        #expect(try text(path) == "{}")
        #expect(await configs.copyIn(reference: reference(sandbox.documents.appending(path: "gone.json"))) == nil)
    }

    @Test func aNameKeepsItsLettersOfEveryScriptAndLosesEachHalfOfAnEmoji() async throws {
        let sandbox = try Sandbox()
        let configs = AppConfigFiles(directories: sandbox.directories)
        let picked = reference(try sandbox.document("Принтер 😀.json", "{}"))

        let path = try #require(await configs.copyIn(reference: picked))

        #expect(URL(filePath: path).lastPathComponent == "Принтер __.json")
    }

    @Test func theExportedFilesArriveInThePickedFolderBesideTheOnesOfTheirName() async throws {
        let sandbox = try Sandbox()
        let configs = AppConfigFiles(directories: sandbox.directories)
        let export = configs.exportDirectory()
        #expect(export == sandbox.directories.noBackup.appending(path: "configs").path(percentEncoded: false))
        let printer = try sandbox.file(URL(filePath: export), "My printer.orca_printer", "printer")
        let filament = try sandbox.file(URL(filePath: export), "PLA.orca_filament", "filament")
        let picked = sandbox.documents.appending(path: "Exported", directoryHint: .isDirectory)
        try sandbox.document("Exported/PLA.orca_filament", "older")
        let folder = AppDocumentAccess(directories: sandbox.directories).reference(to: picked)

        let written = await configs.copyOut(
            files: [printer.path(percentEncoded: false), filament.path(percentEncoded: false), export + "/gone.orca_printer"],
            folder: folder
        )

        #expect(written == 2)
        #expect(names(picked) == ["My printer.orca_printer", "PLA 2.orca_filament", "PLA.orca_filament"])
        #expect(try text(picked.appending(path: "PLA.orca_filament")) == "older")
        #expect(try text(picked.appending(path: "PLA 2.orca_filament")) == "filament")
        let gone = reference(sandbox.documents.appending(path: "Gone"))
        #expect(await configs.copyOut(files: [printer.path(percentEncoded: false)], folder: gone) == 0)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }
}
