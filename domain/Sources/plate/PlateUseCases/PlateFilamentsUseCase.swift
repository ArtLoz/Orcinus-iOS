// Port of :domain PlateUseCases.kt of the Android version: PlateFilamentsUseCase.

import CoreConcurrency
import CoreModel
import SlicingAPI

/// Selects a preset as OrcaSlicer's sidebar does, and brings the plate to the
/// presets that come with it. Nothing changes while the plate is busy, while an
/// object's placement is settling, or before a printer is set up.

/// The filaments of the plate, as OrcaSlicer's sidebar keeps them: another one
/// joins it (Sidebar::add_custom_filament), one leaves it
/// (Sidebar::delete_filament), a slot takes another preset, or a slot is given
/// another colour. The plate follows the change, since it prints with them.
public final class PlateFilamentsUseCase: Sendable {
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets
    private let flushVolumes: FlushVolumesUpdater
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// Plater::on_filaments_delete() and on_filament_count_change() of the objects and plates.
    private let renumbering: PlateFilamentRenumbering?

    public init(
        presetManager: any PresetManager,
        platePresets: PlatePresets,
        flushVolumes: @escaping FlushVolumesUpdater,
        repository: any PlateRepository,
        applicationScope: AppScope,
        renumbering: PlateFilamentRenumbering? = nil
    ) {
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.flushVolumes = flushVolumes
        self.repository = repository
        self.applicationScope = applicationScope
        self.renumbering = renumbering
    }

    /// Sidebar::add_custom_filament(): the added filament is the last physical
    /// one. With mixed filaments it goes in before them, and their objects and
    /// painting move up one; then on_filament_count_change().
    public func add() { launchChanges([addition()]) }

    private func addition(_ color: String? = nil, _ preset: String? = nil) -> Change {
        Change(
            flush: .filamentAdded,
            index: nil,
            plate: { before, count in
                if let presets = self.repository.state.value.presets, !presets.mixedFilaments.isEmpty {
                    await self.renumbering?.inserted(presets.physicalFilaments - 1)
                }
                await self.renumbering?.countChanged(count, before)
            }
        ) { await self.presetManager.addFilament(color: color, preset: preset) }
    }

    /// create_mixed_filament_from_result() after MixedFilamentDialog's OK: the
    /// mix joins as the last filament, and on_filament_count_change() follows.
    /// The desktop app leaves the flushing volumes as they are.
    public func addMixed(_ mix: MixedFilament) { launchChanges([mixedAddition(mix)]) }

    private func mixedAddition(_ mix: MixedFilament) -> Change {
        Change(flush: nil, index: nil, plate: { before, count in await self.renumbering?.countChanged(count, before) }) {
            await self.presetManager.addMixedFilament(mix: mix)
        }
    }

    /// apply_textured_mesh_import_result(): TextureImportDialog's new filaments
    /// join while the load waits for them, each physical one ([color] to its
    /// preset) with Sidebar::add_custom_filament() before the mixed ones, then
    /// each mixed one. Answers whether they all joined.
    public func addForImport(_ physical: [(String, String)], _ mixed: [MixedFilament]) async -> Bool {
        if physical.isEmpty && mixed.isEmpty { return true }
        repository.update { state in
            state.changingPresets = true
            state.problem = nil
        }
        return await runChanges(physical.map { color, preset in addition(color, preset) } + mixed.map { mixedAddition($0) })
    }

    /// Sidebar::edit_mixed_filament() after the dialog's OK: the mixed filament at [slot] takes the mix.
    public func editMixed(_ slot: Int, _ mix: MixedFilament) {
        change(nil, slot) { await self.presetManager.editMixedFilament(slot: slot, mix: mix) }
    }

    /// Sidebar::remove_all_mixed_filaments() after its question: every mixed
    /// filament leaves, from the last, as delete_mixed_filament_at() deletes
    /// them one by one.
    public func removeAllMixed() {
        let slots = (repository.state.value.presets?.mixedFilaments ?? []).map(\.slot).sorted(by: >)
        if slots.isEmpty { return }
        launchChanges(slots.map { slot in removal(slot, -1) })
    }

    /// MixedFilamentDialog's preview, OK state and recommendations; null when the engine cannot tell.
    public func preview(_ mix: MixedFilament) async -> MixedFilamentPreview? { await presetManager.previewMixedFilament(mix: mix) }

    /// ColorDecomposeDialog of the filament at [slot] (Sidebar::decompose_filament_color()),
    /// its results for [preferredType], empty for the type it opens with; null when the engine cannot tell.
    public func decomposition(_ slot: Int, _ preferredType: String = "") async -> ColorDecomposition? {
        await presetManager.decomposeColor(slot: slot, target: "", preferredType: preferredType)
    }

    /// PlaterPresetComboBox's clr_picker: Bambu Lab's official colours
    /// FilamentPickerDialog offers for the filament at [index]; null when the
    /// engine cannot tell, which leaves the general colour picker.
    public func colorCodes(_ index: Int) async -> FilamentColorCodes? {
        if case .success(let success) = await presetManager.filamentColorCodes(index: index) { success.codes } else { nil }
    }

    /// Sidebar::decompose_filament_color() after the dialog's OK and the question about the
    /// base colours the project lacks: each of them joins as the last physical filament
    /// (add_custom_filament() with its official colour and preset) and becomes its component
    /// of the mix, which then joins (create_mixed_filament_from_result()). A result that
    /// makes no mix changes nothing. set_created_standard_component_metadata() is left out:
    /// neither filament_id nor filament_type is a project option, so it writes nothing.
    public func decompose(_ result: ColorDecomposeResult) {
        guard var mix = result.mix else { return }
        let state = repository.state.value
        guard let presets = state.presets else { return }
        // combos_filament.size(): the physical filaments before the first one is added.
        let physical: Int
        if presets.mixedFilaments.isEmpty {
            guard let count = state.profiles?.allFilaments.count else { return }
            physical = count
        } else {
            physical = presets.physicalFilaments
        }
        for (order, missing) in result.missing.enumerated() where mix.components.indices.contains(missing.component) {
            mix.components[missing.component] = physical + order + 1
        }
        launchChanges(result.missing.map { addition($0.color, $0.preset.isEmpty ? nil : $0.preset) } + [mixedAddition(mix)])
    }

    /// Sidebar::delete_filament(): the filament at [index] leaves, and
    /// [mergeInto] (from 0 among the filaments before, -1 for none) takes its
    /// objects, facets and filament changes, as "Merge with" asks
    /// (Sidebar::change_filament()).
    public func remove(_ index: Int, _ mergeInto: Int = -1) { launchChanges([removal(index, mergeInto)]) }

    private func removal(_ index: Int, _ mergeInto: Int) -> Change {
        Change(
            flush: .filamentRemoved,
            index: index,
            plate: { _, count in await self.renumbering?.deleted(index, mergeInto > index ? mergeInto - 1 : mergeInto, count) }
        ) { await self.presetManager.removeFilament(index: index) }
    }

    public func select(_ index: Int, _ name: ProfileId) {
        change(.filamentChanged, index) { await self.presetManager.selectFilament(index: index, name: name) }
    }

    /// PlaterPresetComboBox::sync_colour_config(): the filament at [index] takes [colors], fading when [gradient].
    public func setColor(_ index: Int, _ colors: [String], _ gradient: Bool) {
        change(.colorChanged, index) { await self.presetManager.setFilamentColor(index: index, colors: colors, gradient: gradient) }
    }

    /// A change of the filaments: [action], then [plate] with the number of
    /// filaments before and after, then the flushing volumes of [flush] (none
    /// when null) for the filament at [index], the added one when null.
    private struct Change: Sendable {
        let flush: FlushVolumesChange?
        let index: Int?
        var plate: @Sendable (_ before: Int, _ count: Int) async -> Void = { _, _ in }
        let action: @Sendable () async -> PresetsOutcome
    }

    private func change(_ flush: FlushVolumesChange?, _ index: Int?, action: @escaping @Sendable () async -> PresetsOutcome) {
        launchChanges([Change(flush: flush, index: index, action: action)])
    }

    /// Runs each change's action in turn, brings the plate to the presets it
    /// leaves, the objects and plates to the filaments, and then the flushing
    /// volumes to the filaments, as the sidebar's handlers end with
    /// auto_calc_flushing_volumes(). A change that fails ends the run.
    private func launchChanges(_ changes: [Change]) {
        var started = false
        repository.update { state in
            started = false
            if state.busy || state.objects.contains(where: { $0.placing }) || state.profiles == nil { return }
            started = true
            state.changingPresets = true
            state.problem = nil
        }
        if !started { return }
        applicationScope.launch { _ = await self.runChanges(changes) }
    }

    private func runChanges(_ changes: [Change]) async -> Bool {
        for (position, change) in changes.enumerated() {
            guard let selection = repository.state.value.profiles else { return false }
            if position > 0 { repository.update { $0.changingPresets = true } }
            let outcome = await change.action()
            await platePresets.apply(before: selection, outcome: outcome)
            guard case .success = outcome else { return false }
            // on_select_preset() of a filament and the colour's update_project_dirty_from_presets().
            repository.update { $0 = $0.withOtherChanges() }
            guard let count = repository.state.value.profiles?.allFilaments.count else { return false }
            await change.plate(selection.allFilaments.count, count)
            guard let flush = change.flush else { continue }
            // Sidebar::add_custom_filament(): auto_calc_flushing_volumes(insert_pos), the
            // added physical filament, which comes before any mixed ones.
            var added = count - 1
            if let presets = repository.state.value.presets, !presets.mixedFilaments.isEmpty { added = presets.physicalFilaments - 1 }
            await flushVolumes(flush, change.index ?? added)
        }
        return true
    }
}
