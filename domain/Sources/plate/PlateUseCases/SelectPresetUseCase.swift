// Port of :domain PlateUseCases.kt of the Android version: SelectPresetUseCase.

import CoreConcurrency
import CoreModel
import SlicingAPI

public final class SelectPresetUseCase: Sendable {
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets
    private let flushVolumes: FlushVolumesUpdater
    private let settingsTabs: PresetSettingsTabs
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(
        presetManager: any PresetManager,
        platePresets: PlatePresets,
        flushVolumes: @escaping FlushVolumesUpdater,
        settingsTabs: PresetSettingsTabs,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.flushVolumes = flushVolumes
        self.settingsTabs = settingsTabs
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// Tab::select_preset() of [choice], which asks about the unsaved changes
    /// of the edited preset, then of the presets that depend on it; [answers]
    /// are what the user answered so far.
    public func callAsFunction(_ choice: PresetChoice, _ answers: [PresetChangeAction] = []) {
        var before: SlicingProfileSelection?
        repository.update { state in
            before = nil
            if state.busy || state.objects.contains(where: { $0.placing }) { return }
            guard let profiles = state.profiles else { return }
            before = profiles
            state.changingPresets = true
            state.problem = nil
            state.presetChange = nil
        }
        guard let selection = before else { return }
        applicationScope.launch { await self.select(choice, answers, selection) }
    }

    /// Plater::priv::on_select_bed_type(): the sidebar's plate type, which the
    /// project prints on and OrcaSlicer remembers for the printer.
    public func selectBedType(_ value: String) {
        var before: SlicingProfileSelection?
        repository.update { state in
            before = nil
            if state.busy || state.objects.contains(where: { $0.placing }) || state.presets?.bedType == value { return }
            guard let profiles = state.profiles else { return }
            before = profiles
            state.changingPresets = true
            state.problem = nil
            state.presetChange = nil
        }
        guard let selection = before else { return }
        applicationScope.launch {
            let outcome = await self.presetManager.selectBedType(value: value)
            await self.platePresets.apply(before: selection, outcome: outcome)
            if case .success = outcome { self.repository.update { $0 = $0.withOtherChanges() } }
        }
    }

    /// DiffPresetDialog's Transfer (MainFrame::bind_diff_dialog): the values the
    /// tree has selected move from the left preset of every kind into its right
    /// one, the printer first, as the desktop app transfers them in turn. The
    /// app selects each right preset and keeps the values as unsaved changes.
    public func transfer(_ transfers: [PresetTransfer]) {
        var before: SlicingProfileSelection?
        repository.update { state in
            before = nil
            if state.busy || state.objects.contains(where: { $0.placing }) { return }
            guard let profiles = state.profiles else { return }
            before = profiles
            state.changingPresets = true
            state.problem = nil
            state.presetChange = nil
        }
        guard let selection = before else { return }
        let moved = transfers.filter { !$0.options.isEmpty }
        if moved.isEmpty {
            repository.update { $0.changingPresets = false }
            return
        }
        applicationScope.launch {
            for transfer in moved {
                // The presets the previous transfer left behind.
                let start = self.repository.state.value.profiles ?? selection
                self.repository.update { $0.changingPresets = true }
                let outcome = await self.presetManager.transferPresetOptions(
                    kind: transfer.kind,
                    from: transfer.from,
                    to: transfer.to,
                    options: transfer.options
                )
                if case .unsavedChanges(let unsavedChanges) = outcome {
                    self.repository.update { state in
                        state.changingPresets = false
                        state.presetChange = unsavedChanges.pending(transfer.choice(), [])
                    }
                    return
                }
                await self.platePresets.apply(before: start, outcome: outcome)
                guard case .success = outcome else { return }
                await self.updateFlushVolumes(start)
                // The preset now holds other values, which slice differently; Tab::on_presets_changed().
                self.repository.update { state in
                    var resliced = state
                    resliced.result = nil
                    state = resliced.withOtherChanges()
                }
            }
        }
    }

    /// The Transfer and Discard buttons of the unsaved-changes dialog: the
    /// choice that waits runs again with what happens to the changes, which
    /// the engine applies once every question is answered.
    public func resolve(_ action: PresetChangeAction) {
        guard let pending = repository.state.value.presetChange else { return }
        callAsFunction(pending.choice, pending.answers + [action])
    }

    /// Its Save button: the changes are saved as [save] says, which leaves the
    /// preset unmodified, so the choice that waits runs with the answers before
    /// it (UnsavedChangesDialog::save() saves before the next question).
    public func save(_ save: PresetSave) {
        guard let pending = repository.state.value.presetChange else { return }
        var selection: SlicingProfileSelection?
        repository.update { state in
            selection = nil
            if state.busy || state.objects.contains(where: { $0.placing }) { return }
            guard let profiles = state.profiles else { return }
            selection = profiles
            state.changingPresets = true
            state.problem = nil
            state.presetChange = nil
        }
        guard let before = selection else { return }
        applicationScope.launch {
            await self.settingsTabs.save(pending.kind, save)
            // The saved preset has no changes left; the selection asks about the next one that has.
            await self.select(pending.choice, pending.answers, before)
        }
    }

    /// Its Cancel button: nothing is selected and the changes stay, unless the
    /// question was about a preset that depends on the selected one and suits
    /// the new one, which Tab::select_preset() goes on with.
    public func cancelPresetChange() {
        guard let pending = repository.state.value.presetChange else { return }
        if pending.cancelSelects {
            callAsFunction(pending.choice, pending.answers + [.cancel])
        } else {
            repository.update { $0.presetChange = nil }
        }
    }

    private func select(_ choice: PresetChoice, _ answers: [PresetChangeAction], _ before: SlicingProfileSelection) async {
        let outcome = await presetManager.selectPreset(choice: choice, answers: answers)
        switch outcome {
        // Tab::may_discard_current_dirty_preset(): the app asks the user
        // what happens to the changes, and selects again with the answers.
        case .unsavedChanges(let unsavedChanges):
            repository.update { state in
                state.changingPresets = false
                state.presetChange = unsavedChanges.pending(choice, answers)
            }
        default:
            await platePresets.apply(before: before, outcome: outcome)
            if case .success = outcome {
                // Tab::select_preset()'s on_presets_changed(): update_project_dirty_from_presets().
                repository.update { $0 = $0.withOtherChanges() }
                await updateFlushVolumes(before)
            }
        }
    }

    /// Sidebar::edit_filament(): the filament tab selects the preset of filament
    /// slot [slot] and edits that slot until its page closes.
    public func editFilament(_ slot: Int) { callAsFunction(.editFilament(PresetChoice.EditFilament(slot: slot))) }

    /// ParamsDialog closing (Sidebar::finish_param_edit()): the filament tab edits no slot any more.
    public func finishFilamentEdit() {
        applicationScope.launch { await self.presetManager.finishFilamentEdit() }
    }

    /// on_select_preset(): another printer works every filament's volumes out
    /// again, another filament its own.
    private func updateFlushVolumes(_ before: SlicingProfileSelection) async {
        guard let after = repository.state.value.profiles else { return }
        let filaments = after.allFilaments
        let changed = filaments.indices.first { filaments[$0] != before.allFilaments.getOrNull($0) }
        if after.printer != before.printer {
            await flushVolumes(.printerChanged, -1)
        } else if let changed {
            await flushVolumes(.filamentChanged, changed)
        }
    }
}

// SelectPresetUseCase's own extensions, which Kotlin declares inside the class.

private extension PresetsOutcome.UnsavedChanges {
    /// The question of [choice] that waits, after [answers].
    func pending(_ choice: PresetChoice, _ answers: [PresetChangeAction]) -> PendingPresetChange {
        PendingPresetChange(
            choice: choice,
            kind: kind,
            changes: changes,
            canTransfer: canTransfer,
            saveName: saveName,
            saveNameCopySuffix: saveNameCopySuffix,
            saveCanOverwrite: saveCanOverwrite,
            answers: answers,
            presetName: presetName,
            transferDropsVariants: transferDropsVariants,
            cancelSelects: cancelSelects
        )
    }
}

private extension PresetTransfer {
    /// The preset the transfer selects, as the sidebar would select it.
    func choice() -> PresetChoice {
        switch kind {
        case .printer: .printer(PresetChoice.Printer(preset: ProfileId(to)))
        case .filament: .filament(PresetChoice.Filament(preset: ProfileId(to)))
        default: .process(PresetChoice.Process(preset: ProfileId(to)))
        }
    }
}
