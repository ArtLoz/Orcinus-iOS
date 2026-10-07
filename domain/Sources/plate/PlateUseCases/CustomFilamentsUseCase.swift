// Port of :domain PlateUseCases.kt of the Android version: CustomFilamentsUseCase.

import CoreModel
import SlicingAPI

/// OrcaSlicer's CreateFilamentPresetDialog and EditFilamentPresetDialog: the
/// filaments of the user's own. A filament that is created or a preset that is
/// deleted changes the installed presets, so the sidebar and the plate follow
/// them, as the desktop app updates its combo boxes.
public final class CustomFilamentsUseCase: Sendable {
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets

    public init(presetManager: any PresetManager, platePresets: PlatePresets) {
        self.presetManager = presetManager
        self.platePresets = platePresets
    }

    /// What the create dialog offers for [type] and [baseFilament].
    public func options(_ type: String = "", _ baseFilament: String = "") async -> CreateFilamentOptionsOutcome {
        await presetManager.createFilamentOptions(type: type, baseFilament: baseFilament)
    }

    /// Its Create button, with what the user answered so far.
    public func create(_ request: CreateFilamentRequest, _ answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        let outcome = await presetManager.createFilament(request: request, answers: answers)
        await follow(outcome)
        return outcome
    }

    /// The filaments of the user's own, which the app lists to edit.
    public func filaments() async -> CustomFilamentsOutcome { await presetManager.customFilaments() }

    /// What the edit dialog shows for one of them.
    public func presets(_ filamentId: String) async -> FilamentPresetsOutcome { await presetManager.filamentPresets(filamentId: filamentId) }

    /// Its Delete button.
    public func deletePreset(_ preset: String, _ answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        let outcome = await presetManager.deleteFilamentPreset(preset: preset, answers: answers)
        await follow(outcome)
        return outcome
    }

    /// Its "Delete" button: every preset of the filament.
    public func deleteFilament(_ filamentId: String, _ answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        let outcome = await presetManager.deleteFilament(filamentId: filamentId, answers: answers)
        await follow(outcome)
        return outcome
    }

    /// CreatePresetForPrinterDialog, which its "+ Add Preset" opens: the printers and the presets each of them can copy.
    public func presetSources(_ filamentId: String) async -> FilamentPresetsOutcome {
        await presetManager.filamentPresetSources(filamentId: filamentId)
    }

    /// Its OK: a preset of the filament for [printer], copied from [preset].
    public func addPreset(
        _ filamentId: String,
        _ printer: String,
        _ preset: String,
        _ answers: LinkedHashMap<String, Bool> = [:]
    ) async -> PresetCreationOutcome {
        let outcome = await presetManager.addFilamentPreset(filamentId: filamentId, printer: printer, preset: preset, answers: answers)
        await follow(outcome)
        return outcome
    }

    private func follow(_ outcome: PresetCreationOutcome) async {
        if case .success = outcome {
            await platePresets.apply(before: nil, outcome: presetManager.presets())
        }
    }
}
