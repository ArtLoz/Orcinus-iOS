// iOS: the directories the Android version's adapters take from their Context.

import Foundation

/// The app's own directories, which the Android version's adapters take from
/// their Context: [files] is filesDir, Application Support/orca-app, which the
/// device's backup copies; [noBackup] is noBackupFilesDir, Application
/// Support/orca-app-nobackup, which it does not; [cache] is cacheDir,
/// Caches/orca-app, which the system may empty while the app is not running.
/// The engine's own data, Application Support/orca/data, is another folder.
public struct AppDirectories: Sendable {
    public var files: URL
    public var noBackup: URL
    public var cache: URL

    public init(files: URL, noBackup: URL, cache: URL) {
        self.files = files
        self.noBackup = noBackup
        self.cache = cache
    }

    /// The app's directories, made where they are missing, with [noBackup]
    /// excluded from the backup, as Android excludes noBackupFilesDir.
    public static func live() throws -> AppDirectories {
        let manager = FileManager.default
        return try make(
            support: manager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true),
            caches: manager.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        )
    }

    /// live() under [support] and [caches].
    static func make(support: URL, caches: URL) throws -> AppDirectories {
        let directories = AppDirectories(
            files: support.appending(path: "orca-app", directoryHint: .isDirectory),
            noBackup: support.appending(path: "orca-app-nobackup", directoryHint: .isDirectory),
            cache: caches.appending(path: "orca-app", directoryHint: .isDirectory)
        )
        for directory in [directories.files, directories.noBackup, directories.cache] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        // The flag goes with the folder, so a folder made again gets it again at the next start.
        var noBackup = directories.noBackup
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try noBackup.setResourceValues(values)
        return directories
    }
}
