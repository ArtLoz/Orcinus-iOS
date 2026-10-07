// Port of :storage:android DocumentCopies.kt of the Android version.

import CoreModel
import Foundation

/// A copy of [document] under its own name in files/[folder], each in a folder
/// of its own, so that copies of the same name stay apart; null when it could
/// not be read.
func keepDocumentCopy(
    _ document: ExternalDocumentReference,
    folder: String,
    directories: AppDirectories,
    bookmarks: DocumentBookmarks
) -> String? {
    guard let reference = URL(string: document.value) else { return nil }
    let copied = try? bookmarks.reading(document) { url -> String? in
        let name = displayNameOf(url) ?? reference.lastPathComponent
        let target = File(File(directories.files, folder), randomUUID())
        if !target.mkdirs() { return nil }
        let file = File(target, name.replacingOccurrences(of: "/", with: "_"))
        let copied: Bool
        do {
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            let output = try file.outputStream()
            defer { try? output.close() }
            try copyStream(from: input, to: output)
            copied = true
        } catch {
            copied = false
        }
        if !copied { target.deleteRecursively() }
        return copied ? file.absolutePath : nil
    }
    return copied ?? nil
}

/// OpenableColumns.DISPLAY_NAME: the document's name in the file system, its extension with it.
func displayNameOf(_ url: URL) -> String? {
    try? url.resourceValues(forKeys: [.nameKey]).name
}
