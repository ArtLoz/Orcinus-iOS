// Port of :storage:api DocumentAccess.kt of the Android version.

import CoreModel
import Foundation

/// The documents the app keeps lists of (MainFrame's recent projects, the
/// documents model files were copied from): the app's access to them across
/// starts, what they are called, when they last changed, and what they hold.
public protocol DocumentAccess: Sendable {
    /// Keeps the app's access to [document] after it restarts for [holder], the
    /// list that needs it; nothing for a document that grants none.
    func keep(document: ExternalDocumentReference, holder: String)

    /// [holder] no longer needs [document]; the access goes once no list keeps it.
    func release(document: ExternalDocumentReference, holder: String)

    /// The document's name and when it last changed; null while it is gone or cannot be read (wxFileExists()).
    func describe(document: ExternalDocumentReference) -> DocumentDescription?

    /// The document to read; null when it cannot be opened.
    ///
    /// Java's InputStream is Foundation's `InputStream` here.
    func open(document: ExternalDocumentReference) -> InputStream?
}

/// A document's name and when it last changed, in milliseconds since the epoch; null where it does not say.
public struct DocumentDescription: Hashable, Sendable {
    public var name: String
    public var modified: Int64?

    public init(name: String, modified: Int64?) {
        self.name = name
        self.modified = modified
    }
}
