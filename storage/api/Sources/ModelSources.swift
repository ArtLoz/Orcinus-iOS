// Port of :storage:api ModelSources.kt of the Android version.

import CoreModel

/// The documents the model files in app storage were copied from. The engine
/// reads a copy, so a volume's file (ModelVolume::source.input_file) names
/// the copy; "Reload from disk" reads the document it came from again. The
/// app keeps its access to the documents of the latest copies.
public protocol ModelSources: Sendable {
    /// The document the copy at [file] was made from; null for a copy the app does not know of.
    func documentOf(file: String) -> ExternalDocumentReference?

    /// The copy at [file] was made from [document].
    func record(file: String, document: ExternalDocumentReference)

    /// [file] is a file of the device the engine reads as it is, as OrcaSlicer's own models among its resources.
    func isFile(file: String) -> Bool
}
