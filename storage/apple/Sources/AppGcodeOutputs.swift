// Port of :storage:android AppGcodeOutputs.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// G-code in the app's private files/gcode directory.
///
/// GcodeOutputs is a function: [port] is outputFor(name:).
public final class AppGcodeOutputs: Sendable {
    private let directory: File

    public init(directories: AppDirectories) {
        directory = File(directories.files, "gcode")
    }

    public func outputFor(name: String) -> OutputPath {
        directory.mkdirs()
        let fileName = name.replacingOccurrences(of: "/", with: "_").ifBlank("plate")
        return OutputPath(File(directory, "\(fileName).gcode").absolutePath)
    }

    /// The port.
    public var port: GcodeOutputs {
        { name in self.outputFor(name: name) }
    }
}
