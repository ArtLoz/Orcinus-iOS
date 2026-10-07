// Port of :storage:api DocumentExport.kt of the Android version.

import CoreModel

/// Writes a file of the app into a document the user picked, which is how the
/// G-code leaves the app (Plater::export_gcode of the desktop app).
public protocol DocumentExport: Sendable {
    /// False when the document could not be written.
    func copyTo(path: String, document: ExternalDocumentReference) async -> Bool

    /// gcode_add_line_number(): the file with "N<number> " before each of its
    /// lines, from 1; false when the document could not be written.
    func copyNumberedTo(path: String, document: ExternalDocumentReference) async -> Bool

    /// The name the document goes by, which the user may have chosen when it was created; null when unknown.
    func displayName(document: ExternalDocumentReference) async -> String?
}

public extension DocumentExport {
    func displayName(document: ExternalDocumentReference) async -> String? { nil }
}
