import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// The IDEX/IQEX mode of the current plate (Plater::select_plate_by_hover_id()
/// of PLATE_IMEX_MODE_ID): the menu sets a mode, a tap on the plate's mode icon
/// takes the next one (a left click cycles imex_plate_mode_choices()). The undo
/// stack takes "set imex mode", the project's presets count as changed
/// (update_project_dirty_from_presets()), and the plate's G-code no longer
/// applies (PartPlate::set_imex_mode()).
public final class SetPlateImexModeUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// The current plate set to [mode].
    public func callAsFunction(_ mode: String) { repository.update { state in state = state.withPlateImexMode(mode) } }

    /// The plate at [index], once it is the current one, set to the mode after its own.
    public func cycle(_ index: Int) {
        repository.update { state in
            if state.currentPlate != index { return }
            guard let next = (state.presets?.imexModes ?? []).nextImexMode(state.plateSettings.imexMode()) else { return }
            state = state.withPlateImexMode(next)
        }
    }
}

private extension PlateState {
    func withPlateImexMode(_ mode: String) -> PlateState {
        if !canChangePlates { return self }
        let settings = plateSettings.withImexMode(mode)
        if settings == plateSettings { return self }
        var changed = recorded()
        changed.plateSettings = settings
        changed.result = nil
        return changed.withOtherChanges()
    }
}

/// IMEXFilamentPickerPopover::on_filament_selected() of a ghost of the current
/// plate (Plater::on_imex_ghost_click()): the plate's physical [head] prints
/// filament [slot] (from 1). Picking the printer's own routing for the head
/// (first_filament_for_physical_head()) erases its override, so the 3MF carries
/// no no-op one (PartPlate::set_imex_head_filament_map()). The undo stack takes
/// "edit imex head filament", the project counts as changed and the plate's
/// G-code no longer applies.
public final class SetImexHeadFilamentUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ head: Int, _ slot: Int) {
        repository.update { state in
            if !state.canChangePlates { return }
            let pem = state.presets?.imexPhysicalExtruderMap ?? []
            var map = state.plateSettings.imexHeadFilamentMap()
            let defaultLogical = firstFilamentForPhysicalHead(pem, head)
            if defaultLogical >= 0 && slot == defaultLogical + 1 { map.removeValue(forKey: head) } else { map[head] = slot }
            let settings = state.plateSettings.withImexHeadFilamentMap(map)
            if settings == state.plateSettings { return }
            var changed = state.recorded()
            changed.plateSettings = settings
            changed.result = nil
            state = changed.withOtherChanges()
        }
    }
}

/// Plater's on_action_slice_plate() and on_action_slice_all() before they
/// slice: unless the printer tab's "Pre-slice warnings" is off
/// (imex_pre_slice_warnings), the plates in a parallel IDEX/IQEX mode are
/// checked (collect_imex_warnings()) and their concerns asked about
/// ([question]), with "Don't show these warnings again".
public final class ImexSliceWarnings: Sendable {
    private let inspector: any PlateInspector
    private let preferences: AppPreferences
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, preferences: AppPreferences, repository: any PlateRepository) {
        self.inspector = inspector
        self.preferences = preferences
        self.repository = repository
    }

    private let state = StateFlow<ImexSliceWarning?>(nil)
    public var question: StateFlow<ImexSliceWarning?> { state }

    private struct Reply: Sendable {
        var yes: Bool
        var dontShowAgain: Bool
    }

    private let reply = PromptSlot<Reply>()
    /// The question asked last, by number.
    private let asked = Mutex(0)

    /// Whether the engine is asked before [all] plates, or the current one,
    /// slice: the warnings are on and a plate to slice prints in a parallel
    /// mode, its own or the process preset's; collect_imex_warnings() returns
    /// nothing for the others.
    public func concerns(_ all: Bool) -> Bool {
        if preferences.values.value[AppConfigKeys.imexPreSliceWarnings] == "false" { return false }
        return !repository.state.value.parallelPlates(all).isEmpty
    }

    /// Whether slicing goes on: nothing to warn of, or the user said Yes.
    public func proceed(_ all: Bool) async -> Bool {
        if !concerns(all) { return true }
        let plate = repository.state.value
        guard let profiles = plate.profiles else { return true }
        let asked = plate.parallelPlates(all)
        let warnings = await inspector.imexPreSliceWarnings(
            plate: plate.objects.map { $0.placed() },
            profiles: profiles,
            plateSettings: plate.partPlates().map(\.settings),
            plates: asked
        )
        // Kotlin's call throws for a cancelled request.
        if Task.isCancelled { return false }
        let concerns = zip(asked, warnings).filter { !$1.isEmpty }.map { ImexPlateWarnings(plate: $0 + 1, warnings: $1) }
        if concerns.isEmpty { return true }
        let number = self.asked.withLock { number in
            number += 1
            return number
        }
        let answer = await reply.ask { state.update { $0 = ImexSliceWarning(all: all, plates: concerns) } }
        // A question asked meanwhile, which answered this one, keeps its dialog.
        self.asked.withLock { latest in if latest == number { state.update { $0 = nil } } }
        guard let answer else { return false }
        if answer.dontShowAgain { await preferences.set(AppConfigKeys.imexPreSliceWarnings, "false") }
        return answer.yes
    }

    /// RichMessageDialog's Yes or No, and its "Don't show these warnings again".
    public func answer(_ yes: Bool, _ dontShowAgain: Bool) {
        reply.answer(Reply(yes: yes, dontShowAgain: dontShowAgain))
    }
}

private extension PlateState {
    /// The plates to slice that print in a parallel mode, by index.
    func parallelPlates(_ all: Bool) -> [Int] {
        let plates = partPlates()
        let process = presets?.imexProcessMode ?? ""
        let slicing = all ? Array(plates.indices) : [currentPlate]
        return slicing.filter { index in
            guard let plate = plates.getOrNull(index) else { return false }
            return plate.settings.effectiveImexMode(process) != Imex.primary
        }
    }
}
