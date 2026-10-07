// Port of :storage:android ContentResolverModelFileImporter.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

public final class AppModelFileImporter: ModelFileImporter {
    private let directories: AppDirectories
    private let bookmarks: DocumentBookmarks

    /// Where the documents the copies came from are kept, for "Reload from disk"; null keeps none.
    private let sources: ModelSources?

    public init(directories: AppDirectories, sources: ModelSources? = nil) {
        self.directories = directories
        bookmarks = DocumentBookmarks.shared(in: directories)
        self.sources = sources
    }

    public func importModel(reference: ExternalDocumentReference) async -> ModelImportOutcome {
        await importModels(references: [reference])[0]
    }

    /// Every document is copied into a folder of its own under its own name,
    /// so that documents of the same name stay apart; only the files of the
    /// latest import are kept. The folders of every import are named anew, so
    /// a copy's path tells its document apart for good.
    public func importModels(references: [ExternalDocumentReference]) async -> [ModelImportOutcome] {
        let importsDirectory = File(directories.files, "imports")
        if !importsDirectory.exists() && !importsDirectory.mkdirs() {
            return references.map { _ in readFailure("Unable to create the model import directory") }
        }
        let batch = randomUUID()
        let folders = references.indices.map { File(importsDirectory, "\(batch)-\($0)") }
        // The files of the import before go.
        importsDirectory.listFiles()?.forEach { $0.deleteRecursively() }
        return zip(references, folders).map { reference, folder in copy(reference, folder) }
    }

    private func copy(_ reference: ExternalDocumentReference, _ folder: File) -> ModelImportOutcome {
        guard let uri = URL(string: reference.value) else {
            return readFailure("Unable to open the selected document")
        }
        do {
            // The document is read while its access lasts and its reading is
            // coordinated, which brings a document of iCloud Drive down first.
            return try bookmarks.reading(reference) { url in copy(reference, uri, url, folder) }
        } catch {
            // SecurityException: the app may not read the document.
            return readFailure(error.localizedDescription)
        }
    }

    private func copy(_ reference: ExternalDocumentReference, _ uri: URL, _ url: URL, _ folder: File) -> ModelImportOutcome {
        let metadata = readMetadata(uri, url)
        if let size = metadata.size, size > Self.maxModelBytes {
            return .failure(.init(code: .fileTooLarge, message: "The model file is larger than 512 MB"))
        }
        if !folder.exists() && !folder.mkdirs() {
            return readFailure("Unable to create the model import directory")
        }

        // OrcaSlicer names the object after the file, as desktop does when it opens
        // the document, so the copy keeps the document's name.
        let destination = File(folder, toFileName(metadata.displayName))
        let temporary = File(folder, Self.temporaryFileName)
        do {
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            let copiedBytes: Int64
            do {
                let target = try temporary.outputStream()
                defer { try? target.close() }
                copiedBytes = try copyWithLimit(input, target)
            }
            if copiedBytes == 0 {
                temporary.delete()
                return .failure(.init(code: .emptyFile, message: "The selected model file is empty"))
            }
            if !temporary.renameTo(destination) {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            sources?.record(file: destination.absolutePath, document: reference)

            return .success(.init(model: ImportedModelFile(path: ModelPath(destination.absolutePath), displayName: metadata.displayName)))
        } catch is ModelFileTooLarge {
            temporary.delete()
            return .failure(.init(code: .fileTooLarge, message: "The model file is larger than 512 MB"))
        } catch {
            temporary.delete()
            return readFailure(error.localizedDescription)
        }
    }

    /// The document's name and size as the file system gives them; the name of its URL otherwise.
    private func readMetadata(_ uri: URL, _ url: URL) -> DocumentMetadata {
        let fallbackName = uri.lastPathComponent.isEmpty ? "model.stl" : uri.lastPathComponent
        guard let values = try? url.resourceValues(forKeys: [.nameKey, .fileSizeKey]) else {
            return DocumentMetadata(displayName: safeDisplayName(fallbackName), size: nil)
        }
        let name = values.name ?? fallbackName
        let size = values.fileSize.map(Int64.init)
        return DocumentMetadata(displayName: safeDisplayName(name), size: size)
    }

    // Internal for the tests, as toFileName().
    func safeDisplayName(_ name: String) -> String {
        // take(200) counts UTF-16 units; isISOControl() is U+0000-U+001F and U+007F-U+009F.
        let taken = String(decoding: Array(name.utf16.prefix(200)), as: UTF16.self)
        var safe = String.UnicodeScalarView()
        for scalar in taken.unicodeScalars where !(scalar.value <= 0x1F || (0x7F...0x9F).contains(scalar.value)) {
            safe.append(scalar)
        }
        return String(safe).ifBlank("model.stl")
    }

    /// A single path segment of at most 255 UTF-8 bytes that keeps the extension.
    func toFileName(_ displayName: String) -> String {
        let replaced = displayName.replacingOccurrences(of: "/", with: "_")
        let name = replaced == "." || replaced == ".." || replaced == Self.temporaryFileName ? "model.stl" : replaced
        let substring = name.substringAfterLast(".", "")
        let fileExtension = substring.isEmpty ? "" : ".\(substring)"
        // base.length and dropLast(1) count UTF-16 units.
        var base = Array(name.removingSuffix(fileExtension).utf16)
        let extensionUnits = Array(fileExtension.utf16)
        while base.count > 1 && String(decoding: base + extensionUnits, as: UTF16.self).utf8.count > Self.maxFileNameBytes {
            base.removeLast()
        }
        return String(decoding: base + extensionUnits, as: UTF16.self)
    }

    private func copyWithLimit(_ source: FileHandle, _ target: FileHandle) throws -> Int64 {
        var total: Int64 = 0
        while true {
            guard let read = try source.read(upToCount: copyBufferSize), !read.isEmpty else { return total }
            total += Int64(read.count)
            if total > Self.maxModelBytes { throw ModelFileTooLarge() }
            try target.write(contentsOf: read)
        }
    }

    private func readFailure(_ message: String) -> ModelImportOutcome {
        .failure(.init(code: .readFailed, message: message))
    }

    private struct DocumentMetadata {
        let displayName: String
        let size: Int64?
    }

    private struct ModelFileTooLarge: Error {}

    private static let maxModelBytes: Int64 = 512 * 1024 * 1024
    private static let maxFileNameBytes = 255
    private static let temporaryFileName = ".import.part"
}
