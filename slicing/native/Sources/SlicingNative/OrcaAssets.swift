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
}
