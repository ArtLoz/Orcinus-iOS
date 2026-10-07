// Port of :storage:api BedFiles.kt of the Android version.

import CoreModel

/// The files BedShapeDialog loads: a bed's shape, texture or model, which the
/// printer preset then names by path (bed_custom_texture, bed_custom_model).
/// The app keeps a copy of each document under its own name, which the preset
/// can name for good.
public protocol BedFiles: Sendable {
    /// The path of the copy of [document]; null when it could not be read.
    func keep(document: ExternalDocumentReference) async -> String?

    /// Whether the file at [path] is still there (the dialog draws a missing one red).
    func exists(path: String) -> Bool

    /// The size of the file at [path] in bytes.
    func size(path: String) -> Int64
}
