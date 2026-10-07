// Port of :storage:android AppBedFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// Copies in files/bed.
public final class AppBedFiles: BedFiles {
    private let directories: AppDirectories
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        self.directories = directories
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func keep(document: ExternalDocumentReference) async -> String? {
        keepDocumentCopy(document, folder: "bed", directories: directories, bookmarks: bookmarks)
    }

    public func exists(path: String) -> Bool { File(path).exists() }

    public func size(path: String) -> Int64 { File(path).length() }
}
