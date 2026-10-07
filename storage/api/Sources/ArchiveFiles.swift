// Port of :storage:api ArchiveFiles.kt of the Android version.

import CoreModel

/// What unzipping files of an archive gave: the files in app storage, or OrcaSlicer's message why not.
public enum ArchiveExtraction: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var files: [ModelPath]

        public init(files: [ModelPath]) {
            self.files = files
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: OrcaText

        public init(message: OrcaText) {
            self.message = message
        }
    }
}

/// The ZIP archives Plater::preview_zip_archive() opens.
public protocol ArchiveFiles: Sendable {
    /// The files of the archive in the document, as FileArchiveDialog lists
    /// them: every file with an extension but the hidden ones of macOS, by their
    /// paths. Null when the archive cannot be opened.
    func entries(archive: ExternalDocumentReference) async -> [ArchiveEntry]?

    /// Unzips [entries] of the archive into a folder of app storage under their
    /// own names, a name taken twice getting "(1)", "(2)" and so on; the files
    /// unzipped before go.
    func extract(archive: ExternalDocumentReference, entries: [ArchiveEntry]) async -> ArchiveExtraction
}
