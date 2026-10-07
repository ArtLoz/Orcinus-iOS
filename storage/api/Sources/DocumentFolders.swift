// Port of :storage:api DocumentFolders.kt of the Android version.

import CoreModel

/// A folder of the user's documents that the user picked, as the system's document tree.
public protocol DocumentFolders: Sendable {
    /// The document named [name] directly in [folder]; null when the folder has none.
    func find(folder: ExternalDocumentReference, name: String) async -> ExternalDocumentReference?

    /// What the folder is called, as the system names it.
    func displayName(folder: ExternalDocumentReference) async -> String

    /// A new document named [name] in [folder], of [mimeType]; null when it cannot be made.
    func create(folder: ExternalDocumentReference, name: String, mimeType: String) async -> ExternalDocumentReference?
}

public extension DocumentFolders {
    func create(folder: ExternalDocumentReference, name: String, mimeType: String) async -> ExternalDocumentReference? { nil }
}
