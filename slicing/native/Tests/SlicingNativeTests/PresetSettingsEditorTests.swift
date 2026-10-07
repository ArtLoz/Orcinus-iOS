import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// The process tab: the definitions of its settings, the edited preset with
    /// its pages, and a field changed, which leaves the preset with unsaved
    /// changes (GUI_App::has_current_preset_changes()) until they are discarded.
    @Test func theProcessTabChangesASettingUntilTheChangesAreDiscarded() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.presetsOnceSetUp())

        guard case .success(let tab) = await engine.settingsTab(kind: .print) else {
            Issue.record("The process tab has no definitions")
            return
        }
        #expect(tab.tab.kind == .print)
        let definition = try #require(tab.tab.definitions["layer_height"])
        #expect(definition.type == .float)
        #expect(definition.label == "Layer height")
        #expect(definition.sidetext == "mm")
        #expect(definition.category == "Quality")
        #expect(tab.tab.definitions["wall_loops"]?.type == .int)
        #expect(tab.tab.definitions["sparse_infill_pattern"]?.type == .enum)

        let shown = try #require(Self.editedSettings(await engine.settings(kind: .print)))
        #expect(shown.kind == .print)
        #expect(shown.preset == presets.selection.process.value)
        #expect(!shown.dirty)
        #expect(shown.pages.map(\.title).starts(with: ["Quality", "Strength", "Speed", "Support"]))
        #expect(shown.pages.first?.groups.contains { group in group.lines.contains { $0.options.contains { $0.id == "layer_height" } } } == true)
        #expect(shown.modelSettings == nil)
        let original = try #require(shown.settings.first { $0.id == "layer_height" })
        #expect(original.value == "0.2")
        #expect(!original.modified)
        let tooltip = await engine.settingTooltip(kind: .print, id: "layer_height")
        #expect(!tooltip.isEmpty)

        let changed = try #require(Self.editedSettings(await engine.changeSetting(kind: .print, page: shown.activePage, id: "layer_height", text: "0.16")))
        let height = try #require(changed.settings.first { $0.id == "layer_height" })
        #expect(height.value == "0.16")
        #expect(height.modified)
        #expect(changed.dirty)
        #expect(changed.preset == shown.preset)

        guard case .success(let dirty) = await engine.dirtyPresets() else {
            Issue.record("The modified presets were not listed")
            return
        }
        #expect(dirty.presets.map(\.kind) == [.print])
        let process = try #require(dirty.presets.first)
        #expect(process.name == presets.selection.process.value)
        #expect(!process.canOverwrite)
        #expect(process.changes.map(\.id) == ["layer_height"])
        // UnsavedChangesDialog's line: where the setting sits, and its values.
        let change = try #require(process.changes.first)
        #expect(change.category.map(\.msgid) == ["Quality"])
        #expect(change.label.map(\.msgid) == ["Layer height"])
        #expect(change.oldValue == [OrcaText(msgid: "%1%", args: ["0.2"])])
        #expect(change.newValue == [OrcaText(msgid: "%1%", args: ["0.16"])])

        let discarded = try #require(Self.presets(await engine.discardPresetChanges()))
        #expect(discarded.selection == presets.selection)
        #expect(await engine.dirtyPresets() == .success(.init(presets: [])))
        let reverted = try #require(Self.editedSettings(await engine.settings(kind: .print)))
        #expect(!reverted.dirty)
        #expect(reverted.settings.first { $0.id == "layer_height" }?.value == original.value)
    }

    /// Search::OptionsSearcher's catalog: the settings of the process, filament
    /// and printer tabs with the page and group they sit in, which the app
    /// searches once it has translated them.
    @Test func theSearchCatalogListsTheSettingsWhereTheTabsShowThem() async throws {
        let engine = Self.engine
        _ = try #require(await Self.presetsOnceSetUp())

        guard case .success(let catalog) = await engine.searchCatalog() else {
            Issue.record("The search catalog was not listed")
            return
        }
        #expect(Set(catalog.options.map(\.kind)) == [.print, .filament, .printer])
        let layerHeight = try #require(catalog.options.first { $0.kind == .print && $0.id == "layer_height" })
        #expect(layerHeight.key == "layer_height")
        #expect(layerHeight.page.map(\.msgid) == ["Quality"])
        #expect(layerHeight.group.map(\.msgid) == ["Layer height"])
        #expect(layerHeight.label.map(\.msgid) == ["Layer height"])
        #expect(layerHeight.mode == .simple)
        // A search for "nozzle" as the app makes it, in OrcaSlicer's own words.
        let nozzle = catalog.options.filter { option in option.label.contains { $0.msgid.localizedCaseInsensitiveContains("nozzle") } }
        #expect(nozzle.contains { $0.kind == .printer && $0.key == "nozzle_diameter" })
    }

    static func editedSettings(_ outcome: PresetSettingsOutcome) -> PresetSettings? {
        if case .success(let success) = outcome {
            return success.settings
        }
        Issue.record("Settings failed: \(outcome)")
        return nil
    }
}
