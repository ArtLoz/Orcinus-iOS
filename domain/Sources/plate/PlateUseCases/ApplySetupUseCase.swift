// Port of :domain PlateUseCases.kt of the Android version: the Setup
// Wizard's use cases, GetSetupPrintersUseCase, GetSetupFilamentsUseCase and
// ApplySetupUseCase.

import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// The printer models the Setup Wizard offers.
public final class GetSetupPrintersUseCase: Sendable {
    private let presetManager: any PresetManager

    public init(presetManager: any PresetManager) {
        self.presetManager = presetManager
    }

    public func callAsFunction() async -> SetupPrintersOutcome { await presetManager.setupPrinters() }
}

/// The filaments the Setup Wizard offers for the printer models with the ids [models].
public final class GetSetupFilamentsUseCase: Sendable {
    private let presetManager: any PresetManager

    public init(presetManager: any PresetManager) {
        self.presetManager = presetManager
    }

    public func callAsFunction(_ models: [String]) async -> SetupFilamentsOutcome { await presetManager.setupFilaments(models: models) }
}

/// The Setup Wizard's Finish, or its closing while no printer is installed
/// (GuideFrame::run): the engine installs the printers and filaments and selects
/// a printer, and the plate is brought to the new presets. The change runs in
/// the application scope, so it completes when the wizard's screen goes away;
/// the caller gets the engine's answer. Returns null when the plate is busy.
public final class ApplySetupUseCase: Sendable {
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// check_and_keep_current_preset_changes() of the wizard: whether the
    /// presets keep their unsaved changes, but for the unticked ones; null for
    /// Cancel.
    private let keepPresetChanges: @Sendable () async -> KeptPresetChanges?

    public init(
        presetManager: any PresetManager,
        platePresets: PlatePresets,
        repository: any PlateRepository,
        applicationScope: AppScope,
        keepPresetChanges: @escaping @Sendable () async -> KeptPresetChanges? = { KeptPresetChanges.none }
    ) {
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.repository = repository
        self.applicationScope = applicationScope
        self.keepPresetChanges = keepPresetChanges
    }

    /// Installs the printer models with the ids [models] and the [filaments];
    /// null while the plate is busy or when the user cancels the question about
    /// the presets' unsaved changes.
    public func callAsFunction(_ models: [String], _ filaments: [String]) async -> PresetsOutcome? {
        // GuideFrame::apply_config(): the wizard that changes the installed
        // printers or filaments asks about the presets' unsaved changes first.
        var kept = KeptPresetChanges.none
        if await presetManager.setupChangesInstallation(models: models, filaments: filaments) {
            guard let answered = await keepPresetChanges() else { return nil }
            kept = answered
        }
        return await change { [kept] in
            await self.presetManager.applySetup(models: models, filaments: filaments, keepChanges: kept.keep, unticked: kept.unticked)
        }
    }

    /// OrcaSlicer's default printer and filament, when no printer is installed.
    public func defaults() async -> PresetsOutcome? { await change { await self.presetManager.applyDefaultSetup() } }

    private func change(_ apply: @escaping @Sendable () async -> PresetsOutcome) async -> PresetsOutcome? {
        var accepted = false
        var before: SlicingProfileSelection?
        repository.update { state in
            accepted = false
            if state.busy || state.presets == nil || state.objects.contains(where: { $0.placing }) { return }
            accepted = true
            before = state.profiles
            state.changingPresets = true
            state.problem = nil
        }
        if !accepted { return nil }
        // applicationScope.async { }.await(): the change runs in the
        // application scope, and the caller waits for what it came to.
        let applied = Applied()
        await applicationScope.launch { [before] in
            let outcome = await apply()
            await self.platePresets.apply(before: before, outcome: outcome)
            applied.outcome.withLock { $0 = outcome }
        }.value
        return applied.outcome.withLock { $0 }
    }

    /// What the change in the application scope came to: Deferred's value.
    private final class Applied: Sendable {
        let outcome = Mutex<PresetsOutcome?>(nil)
    }
}
