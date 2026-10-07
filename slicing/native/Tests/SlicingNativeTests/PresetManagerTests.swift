import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// The sidebar's nozzle diameter selects the printer of the model with that
    /// nozzle (Sidebar::priv::switch_diameter()), and its filament combo box
    /// another filament, which the engine remembers; a second filament gets its
    /// own preset. The test leaves the selection as it found it.
    @Test func selectingAnotherPrinterAndFilamentChangesTheSelection() async throws {
        let engine = Self.engine
        let before = try #require(await Self.presetsOnceSetUp())
        #expect(before.nozzleDiameters.contains("0.6"))

        let printer = try #require(Self.presets(await engine.selectPreset(choice: .nozzleDiameter(.init(diameter: "0.6")))))
        #expect(printer.selection.printer == ProfileId("MyKlipper 0.6 nozzle"))
        #expect(printer.nozzleDiameter == "0.6")
        #expect(printer.tabPrinters.contains { $0.name == "MyKlipper 0.6 nozzle" && $0.selected })
        // The process follows the printer: a preset compatible with it.
        #expect(printer.processes.contains { $0.name == printer.selection.process.value && $0.selected })

        let petg = ProfileId("Generic PETG @System")
        let filament = try #require(Self.presets(await engine.selectPreset(choice: .filament(.init(preset: petg)))))
        #expect(filament.selection.filament == petg)
        #expect(filament.selection.filaments == [petg])
        #expect(filament.selection.printer == printer.selection.printer)
        #expect(filament.filamentTypes == ["PETG"])
        #expect(filament.filaments.contains { $0.name == petg.value && $0.selected })

        // The engine keeps the selection in its app configuration.
        let remembered = try #require(Self.presets(await engine.presets()))
        #expect(remembered.selection == filament.selection)

        _ = try #require(Self.presets(await engine.selectPreset(choice: .printer(.init(preset: before.selection.printer)))))
        _ = try #require(Self.presets(await engine.selectPreset(choice: .process(.init(preset: before.selection.process)))))
        let restored = try #require(Self.presets(await engine.selectPreset(choice: .filament(.init(preset: before.selection.filament)))))
        #expect(restored.selection == before.selection)
        #expect(restored.nozzleDiameter == before.nozzleDiameter)

        // Sidebar::add_custom_filament(): a second filament, whose preset is chosen apart.
        let added = try #require(Self.presets(await engine.addFilament(color: "#00AE42")))
        #expect(added.selection.filaments == [before.selection.filament, before.selection.filament])
        #expect(added.filamentColors.count == 2)
        let second = try #require(Self.presets(await engine.selectFilament(index: 1, name: petg, action: .ask)))
        #expect(second.selection.filaments == [before.selection.filament, petg])
        #expect(second.filamentTypes == ["PLA", "PETG"])
        let removed = try #require(Self.presets(await engine.removeFilament(index: 1)))
        #expect(removed.selection == before.selection)
        #expect(removed.filamentColors == before.filamentColors)
    }

    /// The presets with a printer installed. The cases after the first-run case
    /// find OrcaSlicer's default printer it installed; one run alone installs it.
    static func presetsOnceSetUp() async -> Presets? {
        guard let presets = presets(await engine.presets()) else { return nil }
        if !presets.setupRequired {
            return presets
        }
        return Self.presets(await engine.applyDefaultSetup())
    }
}
