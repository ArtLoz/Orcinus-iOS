// Port of :storage:android AppFileShare.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The file is copied into the app's cache under the name it is offered by,
/// and the copy's URL is what the share sheet offers (Android's FileProvider
/// offers the copy); only the latest shared file is kept, since the app it
/// went to reads it right away.
///
/// FileShare is a function: [port] is shareable(path:name:).
public final class AppFileShare: Sendable {
    private let cache: File

    public init(directories: AppDirectories) {
        cache = File(directories.cache)
    }

    public func shareable(path: String, name: String) async -> ExternalDocumentReference? {
        let source = File(path)
        if !source.isFile { return nil }
        let folder = File(cache, Self.sharedFolder)
        folder.deleteRecursively()
        if !folder.mkdirs() { return nil }
        let target = File(folder, name.replacingOccurrences(of: "/", with: "_").ifBlank(source.name))
        do {
            try source.copyTo(target, overwrite: true)
        } catch {
            return nil
        }
        return ExternalDocumentReference(target.url.absoluteString)
    }

    /// The port.
    public var port: FileShare {
        { path, name in await self.shareable(path: path, name: name) }
    }

    /// The cache folder the copies are made in (Android's provider paths, shared_files.xml, name it).
    private static let sharedFolder = "shared"
}
