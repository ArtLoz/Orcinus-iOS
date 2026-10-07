// Port of :storage:api FileShare.kt of the Android version.

import CoreModel

/// Android's share sheet: a file of the app is handed to the app the user
/// picks, as a document under [name] it may read. OrcaSlicer has no such
/// command; on a phone it is how a file reaches a messenger, a cloud drive or
/// another slicer, besides being saved into a document.
///
/// `shareable`: The document the file at [path] is offered as; null when it could not be prepared.
public typealias FileShare = @Sendable (_ path: String, _ name: String) async -> ExternalDocumentReference?
