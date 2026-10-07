// Port of :storage:api ConfigFiles.kt of the Android version.

import CoreModel

/// The documents the Import Configs and Export Preset Bundle of OrcaSlicer's
/// File menu work with: the engine reads and writes plain files, so a document
/// the user picked is copied in, and the exported files are copied out.
public protocol ConfigFiles: Sendable {
    /// A copy of the picked document the engine can read; null when it cannot be read.
    func copyIn(reference: ExternalDocumentReference) async -> String?

    /// A directory of the app the engine writes the exported presets into.
    func exportDirectory() -> String

    /// Copies [files] into the folder the user picked; returns how many arrived.
    func copyOut(files: [String], folder: ExternalDocumentReference) async -> Int
}
