// Port of :storage:android AppModelCompanions.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The files an OBJ model names beside it, from the folders the system's
/// folder picker granted (ACTION_OPEN_DOCUMENT_TREE), whose access a bookmark
/// keeps, as Android persists a tree's. A folder holds a document when the
/// document's path leads through it: the files are then found from the
/// document's own folder. The folder the user picks for a document that lies
/// elsewhere, as one of a provider that hands the app a copy does, stands for
/// that document's folder.
public final class AppModelCompanions: ModelCompanions {
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func fetch(model: ModelPath, document: ExternalDocumentReference) async -> [String] {
        guard let url = URL(string: document.value), url.isFileURL else { return copyFrom(model) { _, _ in false } }
        let folders = bookmarks.foldersHolding(url)
        return copyFrom(model) { path, target in
            for (folder, relative) in folders where try copy(folder, parent(relative), path, target) { return true }
            return false
        }
    }

    public func fetch(model: ModelPath, document: ExternalDocumentReference, folder: ExternalDocumentReference) async -> [String] {
        // takePersistableUriPermission(): a folder granted for now only keeps no bookmark; the files still come from it.
        bookmarks.addHolder(Self.holder, to: folder)
        bookmarks.keepBookmark(of: folder)
        let relative = URL(string: document.value).flatMap { bookmarks.path(of: $0, from: folder) }
        let start = relative.map(parent) ?? []
        return copyFrom(model) { path, target in try copy(folder, start, path, target) }
    }

    /// iOS: every document of the file system lies in a folder its URL tells.
    public func folderOf(document: ExternalDocumentReference) -> ExternalDocumentReference? {
        guard let url = URL(string: document.value), url.isFileURL else { return nil }
        return ExternalDocumentReference(url.deletingLastPathComponent().absoluteString)
    }

    /// ObjCompanions.complete() of the copy at [model], each file copied by [copy] where its path leads to one.
    private func copyFrom(_ model: ModelPath, _ copy: (_ path: [String], _ target: File) throws -> Bool) -> [String] {
        let obj = File(model.value)
        if !obj.isFile { return [] }
        return (try? ObjCompanions.complete(obj.url) { path, target in _ = try copy(path, File(target)) }) ?? []
    }

    /// Copies the file at [path] from the folder [parent] of [folder] to
    /// [target]; false when there is none, or the app may not read it.
    private func copy(_ folder: ExternalDocumentReference, _ parent: [String], _ path: [String], _ target: File) throws -> Bool {
        guard let scope = bookmarks.start(folder) else { return false }
        defer { scope.stop() }
        let start = parent.reduce(scope.url) { $0.appending(path: $1, directoryHint: .isDirectory) }
        guard let source = find(start, path) else { return false }
        // Its reading is coordinated, which brings a file of iCloud Drive down first.
        try DocumentBookmarks.coordinateReading(source) { url in
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            target.parentFile?.mkdirs()
            let output = try target.outputStream()
            defer { try? output.close() }
            try copyStream(from: input, to: output)
        }
        return true
    }

    /// The document of [path] from the folder [parent], each name the one of
    /// that name or, failing it, the only one of that name without regard to
    /// case (find_child_case_insensitive()); nil when there is none.
    private func find(_ parent: URL, _ path: [String]) -> URL? {
        var current = parent
        for name in path {
            guard let children = try? FileManager.default.contentsOfDirectory(atPath: current.path(percentEncoded: false)) else { return nil }
            if let exact = children.first(where: { $0 == name }) {
                current = current.appending(path: exact)
            } else {
                let same = children.filter { $0.lowercased() == name.lowercased() }
                guard same.count == 1 else { return nil }
                current = current.appending(path: same[0])
            }
        }
        return current
    }

    /// The names of the folders that lead to the document at [relative], a path from a folder that holds it.
    private func parent(_ relative: String) -> [String] {
        relative.split(separator: "/").dropLast().map(String.init)
    }

    /// iOS: the list that holds the folders, whose bookmarks last while one does (DocumentBookmarks).
    private static let holder = "model_companions"
}
