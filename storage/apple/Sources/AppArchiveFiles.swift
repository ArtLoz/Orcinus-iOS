// Port of :storage:android AppArchiveFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The ZIP archives of Plater::preview_zip_archive(): the document is copied
/// into the app's cache, where its central directory is read as miniz reads it,
/// and the files picked are unzipped into a folder of app storage. An OBJ file
/// that names MTL files goes into a folder of its own, with the files it names
/// that the archive holds beside it, where they were beside it in the archive
/// (ObjCompanions): the desktop app unzips the OBJ file alone.
///
/// iOS: java.util.zip.ZipFile is ZipArchive, which reads archives as Android 14's does.
public final class AppArchiveFiles: ArchiveFiles {
    private let directories: AppDirectories
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        self.directories = directories
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func entries(archive: ExternalDocumentReference) async -> [ArchiveEntry]? {
        guard let file = copied(archive) else { return nil }
        guard let zip = try? ZipArchive(file) else { return nil }
        return zip.entries
            .filter { !$0.isDirectory }
            .map { ArchiveEntry(path: $0.name.replacingOccurrences(of: "\\", with: "/"), size: $0.size) }
            // FileArchiveDialog: a file without an extension, or one of macOS's hidden ones, is left out.
            .filter { $0.path.substringAfterLast("/").contains(".") && !$0.path.hasPrefix("__MACOSX") }
            .stableSorted { $0.path.precedesInUTF16($1.path) }
    }

    public func extract(archive: ExternalDocumentReference, entries: [ArchiveEntry]) async -> ArchiveExtraction {
        let name = displayName(archive)
        // TRN %1% is archive path
        let failed = ArchiveExtraction.failure(.init(message: OrcaText(msgid: "Loading of a ZIP archive on path %1% has failed.", args: [name])))
        guard let file = copied(archive) else { return failed }
        let folder = File(directories.files, Self.unzippedFolder)
        folder.deleteRecursively()
        if !folder.mkdirs() { return failed }
        guard let zip = try? ZipArchive(file) else { return failed }
        var unzipped: [ModelPath] = []
        for (index, wanted) in entries.enumerated() {
            // The path and the size together find the file, as the desktop app finds it.
            guard let entry = zip.entries.first(where: { $0.name.replacingOccurrences(of: "\\", with: "/") == wanted.path && $0.size == wanted.size }) else {
                continue
            }
            let fileName = wanted.path.substringAfterLast("/")
            var target = uniqueFile(folder, fileName)
            do {
                target.parentFile?.mkdirs()
                do {
                    let output = try target.outputStream()
                    defer { try? output.close() }
                    try zip.copy(entry, to: output)
                }
                // iOS: the MTL files are read from the unzipped OBJ file, as ZipArchive gives no stream of an entry.
                if fileName.lowercased().hasSuffix(Self.obj), try namesMaterials(target) {
                    let own = File(File(folder, "\(Self.objFolder)\(index)"), fileName)
                    own.parentFile?.mkdirs()
                    if !target.renameTo(own) { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                    target = own
                    _ = try ObjCompanions.complete(own.url, ObjCompanions.fromZip(zip, entry.name))
                }
            } catch {
                // TRN: First argument = path to file, second argument = error description
                return .failure(.init(message: OrcaText(msgid: "Failed to unzip file to %1%: %2%", args: [target.path, Self.message(of: error)])))
            }
            if !target.isFile {
                return .failure(.init(message: OrcaText(msgid: "Failed to find unzipped file at %1%. Unzipping of file has failed.", args: [target.path])))
            }
            unzipped.append(ModelPath(target.absolutePath))
        }
        return .success(.init(files: unzipped))
    }

    /// Whether the OBJ file names MTL files.
    private func namesMaterials(_ file: File) throws -> Bool {
        guard let stream = InputStream(url: file.url) else { return false }
        stream.open()
        defer { stream.close() }
        return try !ObjCompanions.materialLibraries(stream).isEmpty
    }

    /// The archive in the app's cache, copied once for the listing and once more for the unzipping.
    private func copied(_ archive: ExternalDocumentReference) -> File? {
        let target = File(directories.cache, Self.archiveCopy)
        let copied = try? bookmarks.reading(archive) { url -> File in
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            let output = try target.outputStream()
            defer { try? output.close() }
            try copyStream(from: input, to: output)
            return target
        }
        return copied
    }

    /// The name the document goes by, which stands for the archive's path in the messages.
    private func displayName(_ archive: ExternalDocumentReference) -> String {
        let queried = try? bookmarks.reading(archive, options: .immediatelyAvailableMetadataOnly) { url in displayNameOf(url) }
        return (queried ?? nil) ?? URL(string: archive.value)?.lastPathComponent ?? ""
    }

    /// The desktop app's renaming of a file already unzipped: "name(1).ext", "name(2).ext" and so on.
    private func uniqueFile(_ folder: File, _ fileName: String) -> File {
        let substring = fileName.substringAfterLast(".", "")
        let fileExtension = substring.isEmpty ? "" : ".\(substring)"
        let base = fileName.removingSuffix(fileExtension)
        var candidate = File(folder, fileName)
        var version = 0
        while candidate.exists() {
            version += 1
            candidate = File(folder, "\(base)(\(version))\(fileExtension)")
        }
        return candidate
    }

    /// Throwable.message: what went wrong, as the error says it.
    private static func message(of error: Error) -> String {
        switch error {
        case let error as ZipException: error.description
        case let error as IOException: error.description
        default: error.localizedDescription
        }
    }

    private static let unzippedFolder = "unzipped"
    private static let obj = ".obj"
    private static let objFolder = "obj-"
    private static let archiveCopy = "archive.zip"
}
