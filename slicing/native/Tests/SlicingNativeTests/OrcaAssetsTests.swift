import Foundation
import Testing
@testable import SlicingNative

/// The installed vendor bundles before the engine starts, which the Android
/// version does not look at (docs/android-bugs.md, 41).
struct OrcaAssetsTests {
    private let root: URL
    private let directories: EngineDirectories

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "orca-assets-\(UUID().uuidString)", directoryHint: .isDirectory)
        directories = EngineDirectories(
            data: root.appending(path: "data", directoryHint: .isDirectory),
            resources: root.appending(path: "resources", directoryHint: .isDirectory),
            temporary: root.appending(path: "temporary", directoryHint: .isDirectory),
            translations: root.appending(path: "i18n", directoryHint: .isDirectory)
        )
    }

    private func write(_ path: String, _ text: String = "{}") throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appending(path: path).path(percentEncoded: false))
    }

    private let index = """
    {"filament_list": [{"name": "A", "sub_path": "filament/A.json"}, {"name": "B", "sub_path": "filament/B @x.json"}]}
    """

    @Test func aBundleWithAMissingPresetIsRemoved() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for file in ["filament/A.json", "filament/B @x.json"] { try write("resources/profiles/Library/\(file)") }
        try write("resources/profiles/Library.json", index)
        try write("data/system/Library.json", index)
        try write("data/system/Library/filament/A.json")
        OrcaAssets.removeUnfinishedBundles(directories)
        #expect(!exists("data/system/Library.json"))
        #expect(!exists("data/system/Library"))
        #expect(exists("resources/profiles/Library.json"))
    }

    @Test func aWholeBundleStays() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for place in ["resources/profiles", "data/system"] {
            for file in ["filament/A.json", "filament/B @x.json"] { try write("\(place)/Library/\(file)") }
            try write("\(place)/Library.json", index)
        }
        OrcaAssets.removeUnfinishedBundles(directories)
        #expect(exists("data/system/Library.json"))
        #expect(exists("data/system/Library/filament/B @x.json"))
    }

    @Test func aPresetTheResourcesLackIsNoReasonToInstallAgain() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for place in ["resources/profiles", "data/system"] {
            try write("\(place)/Library/filament/A.json")
            try write("\(place)/Library.json", index)
        }
        OrcaAssets.removeUnfinishedBundles(directories)
        #expect(exists("data/system/Library.json"))
    }

    @Test func anIndexCutShortIsRemovedWhereTheAppShipsTheBundle() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("resources/profiles/Library.json", index)
        try write("data/system/Library.json", "{\"filament_list\": [")
        try write("data/system/Imported.json", "{\"filament_list\": [")
        OrcaAssets.removeUnfinishedBundles(directories)
        #expect(!exists("data/system/Library.json"))
        #expect(exists("data/system/Imported.json"))
    }
}
