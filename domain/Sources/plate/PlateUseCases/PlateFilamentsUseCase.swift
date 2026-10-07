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

    // The added filament is the last one; Sidebar::add_custom_filament() ends with on_filament_count_change().
    public func add() {
        change(.filamentAdded, nil, plate: { before, count in await self.renumbering?.countChanged(count, before) }) {
            await self.presetManager.addFilament()
        }
    }

    /// Sidebar::delete_filament(): the filament at [index] leaves, and
    /// [mergeInto] (from 0 among the filaments before, -1 for none) takes its
    /// objects, facets and filament changes, as "Merge with" asks
    /// (Sidebar::change_filament()).
    public func remove(_ index: Int, _ mergeInto: Int = -1) {
        change(
            .filamentRemoved,
            index,
            plate: { _, count in await self.renumbering?.deleted(index, mergeInto > index ? mergeInto - 1 : mergeInto, count) }
        ) { await self.presetManager.removeFilament(index: index) }
    }

    public func select(_ index: Int, _ name: ProfileId) {
        change(.filamentChanged, index) { await self.presetManager.selectFilament(index: index, name: name) }
    }

    public func setColor(_ index: Int, _ color: String) {
        change(.colorChanged, index) { await self.presetManager.setFilamentColor(index: index, color: color) }
    }

    /// Runs [action], brings the plate to the presets it leaves, the objects
    /// and plates to the filaments ([plate], with the number of filaments
    /// before and after), and then the flushing volumes to the filaments, as
    /// the sidebar's handlers end with auto_calc_flushing_volumes().
    private func change(
        _ flush: FlushVolumesChange,
        _ index: Int?,
        plate: @escaping @Sendable (_ before: Int, _ count: Int) async -> Void = { _, _ in },
        action: @escaping @Sendable () async -> PresetsOutcome
    ) {
        var before: SlicingProfileSelection?
        repository.update { state in
            before = nil
            if state.busy || state.objects.contains(where: { $0.placing }) { return }
            guard let profiles = state.profiles else { return }
            before = profiles
            state.changingPresets = true
            state.problem = nil
        }
        guard let selection = before else { return }
        applicationScope.launch {
            let outcome = await action()
            await self.platePresets.apply(before: selection, outcome: outcome)
            guard case .success = outcome else { return }
            // on_select_preset() of a filament and the colour's update_project_dirty_from_presets().
            self.repository.update { $0 = $0.withOtherChanges() }
            guard let count = self.repository.state.value.profiles?.allFilaments.count else { return }
            await plate(selection.allFilaments.count, count)
            let changed = index ?? (count - 1)
            await self.flushVolumes(flush, changed)
        }
    }
}
