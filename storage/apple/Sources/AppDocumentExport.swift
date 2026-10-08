// Port of :storage:android AppDocumentExport.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// Copies a file of the app into the document the user picked.
///
/// iOS: the document is the file the system wrote where the user exported a
/// placeholder to (or one DocumentFolders made); its content is replaced in
/// place, coordinated with the other processes that read and write it.
public final class AppDocumentExport: DocumentExport {
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func copyTo(path: String, document: ExternalDocumentReference) async -> Bool {
        let source = File(path)
        if !source.isFile { return false }
        do {
            try write(document) { output in
                let input = try source.inputStream()
                defer { try? input.close() }
                try copyStream(from: input, to: output)
            }
        } catch {
            return false
        }
        return true
    }

    public func copyNumberedTo(path: String, document: ExternalDocumentReference) async -> Bool {
        let source = File(path)
        if !source.isFile { return false }
        do {
            try write(document) { output in
                let input = try source.inputStream()
                defer { try? input.close() }
                // std::getline() lines: split at '\n', each written back with one, the last too.
                var numbered = Data()
                var number: Int64 = 1
                var lineStart = true
                while let chunk = try input.read(upToCount: copyBufferSize), !chunk.isEmpty {
                    for byte in chunk {
                        if lineStart {
                            numbered.append(contentsOf: "N\(number) ".utf8)
                            number += 1
                            lineStart = false
                        }
                        numbered.append(byte)
                        if byte == UInt8(ascii: "\n") { lineStart = true }
                    }
                    if numbered.count >= copyBufferSize {
                        try output.write(contentsOf: numbered)
                        numbered.removeAll(keepingCapacity: true)
                    }
                }
                if !lineStart { numbered.append(UInt8(ascii: "\n")) }
                try output.write(contentsOf: numbered)
            }
        } catch {
            return false
        }
        return true
    }

    public func displayName(document: ExternalDocumentReference) async -> String? {
        let name = try? bookmarks.reading(document, options: .immediatelyAvailableMetadataOnly) { url in
            try url.resourceValues(forKeys: [.nameKey]).name
        }
        return name ?? nil
    }

    /// iOS: DocumentsContract.deleteDocument(), with which the app's
    /// AppTroubleshootFiles removes what a failed write left, as the desktop's
    /// SaveAsZip() and ExportAsJson() do; false when the document could not be removed.
    @discardableResult
    public func delete(document: ExternalDocumentReference) -> Bool {
        do {
            try bookmarks.writing(document, options: .forDeleting) { url in try FileManager.default.removeItem(at: url) }
            return true
        } catch {
            return false
        }
    }

    /// openOutputStream(document, "wt"): the document, which must be there, emptied and written by [body].
    private func write(_ document: ExternalDocumentReference, _ body: (FileHandle) throws -> Void) throws {
        try bookmarks.writing(document) { url in
            let output = try File.openForWriting(url.path(percentEncoded: false), flags: O_WRONLY | O_TRUNC)
            defer { try? output.close() }
            try body(output)
        }
    }
}
