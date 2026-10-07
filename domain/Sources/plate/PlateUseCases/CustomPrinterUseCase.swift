// Port of :domain PlateUseCases.kt of the Android version: CustomPrinterUseCase.

import CoreModel
import SlicingAPI

/// OrcaSlicer's CreatePrinterPresetDialog: a printer of the user's own, made
/// from a vendor's preset with the presets it prints with. The installed presets
/// change, so the sidebar and the plate follow them.
public final class CustomPrinterUseCase: Sendable {
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets

    public init(presetManager: any PresetManager, platePresets: PlatePresets) {
        self.presetManager = presetManager
        self.platePresets = platePresets
    }

    /// What the dialog's pages offer for what they are filled in with.
    public func options(_ request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome {
        await presetManager.createPrinterOptions(request: request)
    }

    /// The first page's OK: Success with no name when the second page follows.
    /// A system printer the user switched to instead is installed, and the
    /// sidebar and the plate follow it.
    public func check(_ request: CreatePrinterRequest, _ answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        let outcome = await presetManager.checkPrinterPage(request: request, answers: answers)
        if case .success(let success) = outcome, !success.name.isEmpty {
            await platePresets.apply(before: nil, outcome: presetManager.presets())
        }
        return outcome
    }

    /// Its Create button, with what the user answered so far.
    public func create(_ request: CreatePrinterRequest, _ answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        let outcome = await presetManager.createPrinter(request: request, answers: answers)
        if case .success = outcome {
            await platePresets.apply(before: nil, outcome: presetManager.presets())
        }
        return outcome
    }
}
