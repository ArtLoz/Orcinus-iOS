import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppDocumentExportTests {
    /// The file the system wrote where the user exported a placeholder to.
    private func exported(_ sandbox: Sandbox, _ name: String = "Plate 1.gcode") throws -> ExternalDocumentReference {
        AppDocumentAccess(directories: sandbox.directories).reference(to: try sandbox.document("Exports/\(name)", "placeholder of the export"))
    }

    @Test func theFileReplacesWhatTheDocumentHeld() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", "G28\n")
        let document = try exported(sandbox)

        #expect(await export.copyTo(path: gcode.path(percentEncoded: false), document: document))

        #expect(try text(url(document)) == "G28\n")
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func everyLineIsNumberedAsGcodeAddLineNumberNumbersIt() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let document = try exported(sandbox)
        let cases = [
            ("G28\nG1 X1\n", "N1 G28\nN2 G1 X1\n"),
            ("G28\nG1 X1", "N1 G28\nN2 G1 X1\n"),
            ("\n\n", "N1 \nN2 \n"),
            ("M104 S200\r\nG28", "N1 M104 S200\r\nN2 G28\n"),
            ("", ""),
        ]

        for (source, numbered) in cases {
            let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", source)
            #expect(await export.copyNumberedTo(path: gcode.path(percentEncoded: false), document: document))
            #expect(try text(url(document)) == numbered)
        }
    }

    @Test func aLongFileIsNumberedAcrossItsChunks() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let document = try exported(sandbox)
        let lines = (0..<50_000).map { "G1 X\($0) Y\($0 * 2) E0.0\($0 % 10)" }
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", lines.joined(separator: "\n"))

        #expect(await export.copyNumberedTo(path: gcode.path(percentEncoded: false), document: document))

        let written = try text(url(document))
        #expect(written == lines.enumerated().map { "N\($0.offset + 1) \($0.element)\n" }.joined())
    }

    @Test func nothingIsWrittenWithoutASourceOrADocument() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let gcode = try sandbox.file(sandbox.directories.files, "gcode/plate.gcode", "G28\n")
        let document = try exported(sandbox)
        let gone = reference(sandbox.documents.appending(path: "Exports/gone.gcode"))
        let missing = sandbox.directories.files.appending(path: "gcode/missing.gcode").path(percentEncoded: false)

        #expect(!(await export.copyTo(path: missing, document: document)))
        #expect(!(await export.copyNumberedTo(path: missing, document: document)))
        #expect(!(await export.copyTo(path: gcode.path(percentEncoded: false), document: gone)))
        #expect(!(await export.copyNumberedTo(path: gcode.path(percentEncoded: false), document: gone)))
        #expect(!exists(url(gone)))
        #expect(try text(url(document)) == "placeholder of the export")
    }

    // iOS: delete(document:), which the Android version does with DocumentsContract.
    @Test func aDeletedDocumentIsGone() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let document = try exported(sandbox)

        #expect(export.delete(document: document))

        #expect(!exists(url(document)))
        #expect(!export.delete(document: document))
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func theDocumentGoesByItsNameWithItsExtension() async throws {
        let sandbox = try Sandbox()
        let export = AppDocumentExport(directories: sandbox.directories)
        let document = try exported(sandbox, "Benchy_PLA_1h2m.gcode")

        #expect(await export.displayName(document: document) == "Benchy_PLA_1h2m.gcode")
        #expect(await export.displayName(document: reference(sandbox.documents.appending(path: "gone.gcode"))) == nil)
    }
}
