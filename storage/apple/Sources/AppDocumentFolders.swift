// Port of :storage:android AppDocumentFolders.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The folders the system's document picker grants, read with the file system.
///
/// iOS: a folder's reference is the folder's URL; a document in it is the
/// folder's URL with the document's name, which the folder's access covers
/// as an Android tree grant covers the documents of the tree.
public final class AppDocumentFolders: DocumentFolders {
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func find(folder: ExternalDocumentReference, name: String) async -> ExternalDocumentReference? {
        guard let tree = URL(string: folder.value) else { return nil }
        let found = try? bookmarks.reading(folder, options: .immediatelyAvailableMetadataOnly) { url -> ExternalDocumentReference? in
            let children = try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))
            for child in children where child == name {
                return ExternalDocumentReference(tree.appending(path: child).absoluteString)
            }
            return nil
        }
        return found ?? nil
    }

    public func displayName(folder: ExternalDocumentReference) async -> String {
        let tree = URL(string: folder.value)
        let name = try? bookmarks.reading(folder, options: .immediatelyAvailableMetadataOnly) { url -> String? in
            let values = try url.resourceValues(forKeys: [.localizedNameKey, .nameKey])
            return values.localizedName ?? values.name
        }
        return (name ?? nil) ?? tree?.lastPathComponent ?? ""
    }

    /// iOS: the name is kept whole whatever [mimeType], as Android's provider
    /// keeps it for "application/octet-stream", the type the app creates with.
    public func create(folder: ExternalDocumentReference, name: String, mimeType: String) async -> ExternalDocumentReference? {
        guard let tree = URL(string: folder.value), tree.isFileURL else { return nil }
        // A provider makes "/" of a display name "_"; iOS names cannot hold it.
        let fileName = name.replacingOccurrences(of: "/", with: "_")
        if fileName.isEmpty || fileName == "." || fileName == ".." { return nil }
        let created = try? bookmarks.accessing(folder) { parent in
            createUniqueFile(in: parent, name: fileName).map { ExternalDocumentReference(tree.appending(path: $0.lastPathComponent).absoluteString) }
        }
        return created ?? nil
    }
}
