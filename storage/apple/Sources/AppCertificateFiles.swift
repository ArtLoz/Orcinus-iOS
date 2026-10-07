// Port of :storage:android AppCertificateFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// Copies in files/certificates.
public final class AppCertificateFiles: CertificateFiles {
    private let directories: AppDirectories
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        self.directories = directories
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func keep(document: ExternalDocumentReference) async -> String? {
        keepDocumentCopy(document, folder: "certificates", directories: directories, bookmarks: bookmarks)
    }
}
