import Foundation

/// The directories the engine works in, as OrcaSlicer's desktop app keeps them.
public struct EngineDirectories: Hashable, Sendable {
    /// OrcaSlicer's data directory: OrcaSlicer.conf with the installed printers
    /// and filaments and the selected presets, system/ with the vendor bundles
    /// the engine installs from the resources, user/ with the user's presets.
    public let data: URL
    /// OrcaSlicer's resources the app ships, read only.
    public let resources: URL
    public let temporary: URL
    /// OrcaSlicer's gettext catalogues the app ships, <catalog>.po each, which
    /// the engine translates its own messages with (the Android version's
    /// orca/i18n assets).
    public let translations: URL

    public init(data: URL, resources: URL, temporary: URL, translations: URL) {
        self.data = data
        self.resources = resources
        self.temporary = temporary
        self.translations = translations
    }
}

/// Where the app keeps OrcaSlicer's files: the Android version's OrcaAssets.
/// The resources need no extraction here, unlike the APK's archive: the build
/// copies them into the bundle as plain files (scripts/copy-orca-resources.py).
public enum OrcaAssets {
    public static func directories(bundle: Bundle = .main) throws -> EngineDirectories {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let data = support.appending(path: "orca/data", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        // The vendor bundles are installed again from the resources whenever they
        // are missing, so they are left out of the device's backups.
        var system = data.appending(path: "system", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: system, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try system.setResourceValues(values)

        guard let bundled = bundle.resourceURL?.appending(path: "orca", directoryHint: .isDirectory) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let temporary = FileManager.default.temporaryDirectory.appending(path: "orca", directoryHint: .isDirectory)
        return EngineDirectories(
            data: data,
            resources: bundled.appending(path: "resources", directoryHint: .isDirectory),
            temporary: temporary,
            translations: bundled.appending(path: "i18n", directoryHint: .isDirectory)
        )
    }

    /// Removes the vendor bundles of system/ whose installation did not finish,
    /// so that the engine's start installs them again from the resources.
    ///
    /// OrcaSlicer lays a bundle's index down before the presets it names, and
    /// takes a bundle with an index for an installed one: the app closed in the
    /// middle of it, as on its first start, kept a part of the filament library
    /// for good. Not in the Android version (docs/android-bugs.md, 41).
    static func removeUnfinishedBundles(_ directories: EngineDirectories) {
        let files = FileManager.default
        let system = directories.data.appending(path: "system", directoryHint: .isDirectory)
        let shipped = directories.resources.appending(path: "profiles", directoryHint: .isDirectory)
        let indexes = (try? files.contentsOfDirectory(at: system, includingPropertiesForKeys: nil)) ?? []
        for index in indexes where index.pathExtension == "json" {
            let vendor = index.deletingPathExtension().lastPathComponent
            let installed = system.appending(path: vendor, directoryHint: .isDirectory)
            let resources = shipped.appending(path: vendor, directoryHint: .isDirectory)
            // A preset the resources lack as well would be missing after another installation too.
            let unfinished = presetPaths(index).map { paths in
                paths.contains { path in
                    !files.fileExists(atPath: installed.appending(path: path).path(percentEncoded: false)) &&
                        files.fileExists(atPath: resources.appending(path: path).path(percentEncoded: false))
                }
            } ?? files.fileExists(atPath: shipped.appending(path: "\(vendor).json").path(percentEncoded: false))
            if unfinished {
                // The index last: without it, a bundle counts as not installed.
                try? files.removeItem(at: installed)
                try? files.removeItem(at: index)
            }
        }
    }

    /// The files a bundle's index names, or null for an index that cannot be read.
    private static func presetPaths(_ index: URL) -> [String]? {
        guard let data = try? Data(contentsOf: index),
              let bundle = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return ["machine_model_list", "machine_list", "filament_list", "process_list"].flatMap { list in
            (bundle[list] as? [[String: Any]] ?? []).compactMap { $0["sub_path"] as? String }
        }
    }
}
