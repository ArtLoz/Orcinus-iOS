// Port of :app di/AppUploadFiles.kt of the Android version.

import CoreModel
import Domain
import Foundation
import StorageApple
import Synchronization

/// BackgroundSlicingProcess::prepare_upload()'s temporary files: the copies the
/// upload queue sends, in the app's cache. The queue lives as long as the
/// process, so what an earlier process left there is removed first, as the
/// queue's thread removes its leftovers when it ends.
final class AppUploadFiles: UploadFiles {
    private let cache: URL
    /// Kotlin's `by lazy`: whether the folder was emptied and made, the first time a file was asked for.
    private let prepared = Mutex(false)

    init(directories: AppDirectories) {
        cache = directories.cache
    }

    private var directory: URL {
        let directory = cache.appending(path: "uploads", directoryHint: .isDirectory)
        prepared.withLock { prepared in
            if prepared { return }
            // deleteRecursively() and mkdirs().
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            prepared = true
        }
        return directory
    }

    func newUpload(suffix: String) -> OutputPath {
        // UUID.randomUUID() prints its hexadecimal digits in lower case.
        OutputPath(directory.appending(path: "upload-\(UUID().uuidString.lowercased())\(suffix)").path(percentEncoded: false))
    }

    func copy(source: OutputPath, target: OutputPath) -> Bool {
        do {
            try copyFile(source.value, target.value)
            return true
        } catch {
            return false
        }
    }

    func sizeOf(file: OutputPath) -> Int64 {
        // File.length() of a file; -1 for a folder or a file that is not there.
        guard let values = try? URL(filePath: file.value).resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true
        else { return -1 }
        return Int64(values.fileSize ?? 0)
    }

    func delete(file: OutputPath) {
        try? FileManager.default.removeItem(atPath: file.value)
    }
}

/// Kotlin's File.copyTo(target, overwrite = true) of a file: a file already
/// at [target] goes first, and the folder it goes into is made.
func copyFile(_ source: String, _ target: String) throws {
    let manager = FileManager.default
    var isDirectory: ObjCBool = false
    guard manager.fileExists(atPath: source, isDirectory: &isDirectory), !isDirectory.boolValue else {
        throw CocoaError(.fileReadNoSuchFile)
    }
    if manager.fileExists(atPath: target) {
        try manager.removeItem(atPath: target)
    }
    try manager.createDirectory(at: URL(filePath: target).deletingLastPathComponent(), withIntermediateDirectories: true)
    try manager.copyItem(atPath: source, toPath: target)
}
