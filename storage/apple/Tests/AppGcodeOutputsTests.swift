import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppGcodeOutputsTests {
    @Test func gcodeGoesIntoTheFilesGcodeDirectory() throws {
        let sandbox = try Sandbox()
        let outputs: GcodeOutputs = AppGcodeOutputs(directories: sandbox.directories).port
        let directory = sandbox.directories.files.appending(path: "gcode")

        #expect(outputs("Benchy_plate_1").value == directory.appending(path: "Benchy_plate_1.gcode").path(percentEncoded: false))
        #expect(outputs("a/b").value == directory.appending(path: "a_b.gcode").path(percentEncoded: false))
        #expect(outputs(" ").value == directory.appending(path: "plate.gcode").path(percentEncoded: false))
        #expect(exists(directory))
    }
}
