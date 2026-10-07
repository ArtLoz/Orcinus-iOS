import CoreModel
import Foundation
import SlicingAPI
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// PreferencesDialog's values: AppConfig's default of a key never set, the
    /// value AppConfig::set() leaves, a key of the send dialogs' "recent"
    /// section, and MainFrame's recent projects. This case runs before the
    /// first-run case, so it installs no printer, and it puts back what it changed.
    @Test func theAppConfigurationKeepsItsValuesAndTheRecentProjects() async throws {
        let engine = Self.engine
        let keys = [AppConfigKeys.useInches, AppConfigKeys.maxRecentCount, "orcinus_never_set"]

        guard case .success(let defaults) = await engine.appConfigValues(keys: keys) else {
            Issue.record("The app configuration was not read")
            return
        }
        #expect(Array(defaults.values.keys) == keys)
        #expect(defaults.values == [AppConfigKeys.useInches: "0", AppConfigKeys.maxRecentCount: "18", "orcinus_never_set": ""])

        #expect(await engine.setAppConfigValue(key: AppConfigKeys.useInches, value: "1") == .success(.init(values: [AppConfigKeys.useInches: "1"])))
        #expect(await engine.appConfigValues(keys: [AppConfigKeys.useInches]) == .success(.init(values: [AppConfigKeys.useInches: "1"])))
        #expect(await engine.setAppConfigValue(key: AppConfigKeys.useInches, value: "0") == .success(.init(values: [AppConfigKeys.useInches: "0"])))

        let recent = AppConfigStoreCompanion.recentSection
        #expect(await engine.setAppConfigValue(key: "orcinus_test", value: "kept", section: recent) == .success(.init(values: ["orcinus_test": "kept"])))
        #expect(await engine.appConfigValues(keys: ["orcinus_test"], section: recent) == .success(.init(values: ["orcinus_test": "kept"])))
        // The "app" section is another one.
        #expect(await engine.appConfigValues(keys: ["orcinus_test"]) == .success(.init(values: ["orcinus_test": ""])))
        #expect(await engine.setAppConfigValue(key: "orcinus_test", value: "", section: recent) == .success(.init(values: ["orcinus_test": ""])))

        let before = try #require(await engine.recentProjects())
        let projects = ["b.3mf", "a.3mf", "c.3mf"].map { Self.work.appending(path: $0).path(percentEncoded: false) }
        #expect(await engine.setRecentProjects(projects: projects) == projects)
        #expect(await engine.recentProjects() == projects)
        #expect(await engine.setRecentProjects(projects: before) == before)
    }
}
