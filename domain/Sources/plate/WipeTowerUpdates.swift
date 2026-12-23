import CoreConcurrency
import CoreModel
import SlicingAPI

/// GLCanvas3D::reload_scene() builds the wipe tower volume again whenever the
/// plate, its presets or its settings change, because its size follows the
/// objects and the filaments printed on the plate. The app does the same off the
/// plate state: every change of the objects, the selected presets or the plate's
/// settings asks the engine what the tower looks like now.
public final class WipeTowerUpdates: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// What the tower is described from; the engine is asked again when it
    /// changes. The values of the edited presets count too, since the desktop
    /// app reloads the scene after every change of a preset's value.
    private struct Input: Hashable, Sendable {
        var objects: [PlacedModel]
        var profiles: SlicingProfileSelection?
        var plateSettings: ModelSettings
        var presetValues: [[String]?]
        /// The tower stands on the plate the engine knows as the current one.
        var plate: EnginePlate
    }

    public func start() {
        applicationScope.launch {
            // map { } and distinctUntilChanged() as the collector runs them: on
            // each state it takes, the newest while it was busy.
            var last: Input?
            for await state in self.repository.state.values() {
                let input = Input(
                    objects: state.objects.map { $0.placed() },
                    profiles: state.profiles,
                    plateSettings: state.plateSettings,
                    presetValues: state.presetValues(),
                    plate: state.enginePlate
                )
                if input == last { continue }
                last = input
                await self.describe(input)
            }
        }
    }

    private func describe(_ input: Input) async {
        guard let profiles = input.profiles, !input.objects.isEmpty else {
            repository.update { state in
                if state.wipeTower == nil && state.flushing == WipeTower() { return }
                state.wipeTower = nil
                state.flushing = WipeTower()
            }
            return
        }
        // Kotlin turns the engine's IllegalStateException into a failure; the
        // Swift port answers without throwing.
        let outcome = await inspector.describeWipeTower(plate: input.objects, profiles: profiles, plateSettings: input.plateSettings)
        if Task.isCancelled { return }
        // A tower that cannot be described is simply not drawn; the plate is
        // still sliced, and the engine places the tower itself.
        let described: WipeTower? = if case .success(let success) = outcome { success.tower } else { nil }
        let tower = described.flatMap { $0.shown ? $0 : nil }
        repository.update { state in
            var shown = state
            if state.wipeTower != tower { shown.wipeTower = tower }
            if let described, shown.flushing != described { shown.flushing = described }
            // PartPlateList::set_default_wipe_tower_pos_for_plate(): the desktop
            // app writes the position a new tower takes into the project, so the
            // slicer builds it where the plate shows it; without it the slicer
            // would take wipe_tower_x's own default and print it elsewhere.
            // iOS: WIPE_TOWER_AUTO_MARGIN from the plate's edge, as OrcaSlicer 2.5.3
            // does it; the engine's facade, shared with Android, still takes 1 mm of
            // an older estimate of the size, and the slicer refuses a tower that a
            // newer one puts over the edge (docs/android-bugs.md, 33).
            if var tower, shown.plateSettings.values[wipeTowerX] == nil {
                if let area = state.plate?.geometry.printableArea, !area.isEmpty {
                    (tower.x, tower.y) = tower.movedInside(tower.x, tower.y, area, wipeTowerAutoMargin + tower.brimWidth)
                    shown.wipeTower = tower
                }
                shown.plateSettings = shown.plateSettings.withTowerAt(tower.x, tower.y)
                shown.result = nil
            }
            state = shown
        }
    }
}

/// GLCanvas3D::WipeTowerInfo::apply_wipe_tower(): the tower dragged across the
/// plate is written into the project as wipe_tower_x and wipe_tower_y, which the
/// app keeps among the settings of the plate. G-code sliced before no longer
/// applies, since the print changes with the tower.
public final class MoveWipeTowerUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ x: Double, _ y: Double) {
        repository.update { state in
            guard !state.busy, let tower = state.wipeTower else { return }
            // Selection::translate(): the tower stays on the plate by a margin,
            // WIPE_TOWER_MARGIN once the plate's tower was generated (its G-code),
            // its brim and half a line before.
            let margin = state.result != nil ? wipeTowerMargin : tower.brimWidth + halfTowerLine
            let area = state.plate?.geometry.printableArea
            let (keptX, keptY) = if let area, !area.isEmpty { tower.movedInside(x, y, area, margin) } else { (x, y) }
            // GLCanvas3D::do_move() takes "Move Object" for the tower too.
            var recorded = state.recorded()
            recorded.plateSettings = state.plateSettings.withTowerAt(keptX, keptY)
            // The tower is drawn where it was dropped until the engine answers.
            var dropped = tower
            dropped.x = keptX
            dropped.y = keptY
            recorded.wipeTower = dropped
            recorded.result = nil
            state = recorded
        }
    }
}

extension WipeTower {
    /// WipeTower::move_box_inside_box() of Selection::translate(): the tower's box
    /// (its volume's own, unturned) with its corner at [x], [y] pushed back inside
    /// the bounding box of the plate's [area] by [margin]; a tower that does not
    /// fit inside it stays where it was put.
    func movedInside(_ x: Double, _ y: Double, _ area: [Point2], _ margin: Double) -> (Double, Double) {
        let plateMinX = area.map(\.x).min()!
        let plateMaxX = area.map(\.x).max()!
        let plateMinY = area.map(\.y).min()!
        let plateMaxY = area.map(\.y).max()!
        if width >= plateMaxX - plateMinX - 2 * margin || depth >= plateMaxY - plateMinY - 2 * margin { return (x, y) }
        let dx = if x + width > plateMaxX - margin {
            plateMaxX - margin - (x + width)
        } else if x < plateMinX + margin {
            plateMinX + margin - x
        } else {
            0.0
        }
        let dy = if y + depth > plateMaxY - margin {
            plateMaxY - margin - (y + depth)
        } else if y < plateMinY + margin {
            plateMinY + margin - y
        } else {
            0.0
        }
        return (x + dx, y + dy)
    }
}

/// libslic3r.h
private let wipeTowerMargin = 1.0
private let wipeTowerAutoMargin = 15.0

/// Selection::translate()'s 0.5, the line width of the wipe tower.
private let halfTowerLine = 0.5

private let wipeTowerX = "wipe_tower_x"
private let wipeTowerY = "wipe_tower_y"

private extension ModelSettings {
    /// wipe_tower_x and wipe_tower_y of the project, as the plate keeps them.
    func withTowerAt(_ x: Double, _ y: Double) -> ModelSettings {
        ModelSettings(values.merging([wipeTowerX: towerCoordinate(x), wipeTowerY: towerCoordinate(y)]))
    }
}

private func towerCoordinate(_ value: Double) -> String { formatFixed(value, 3) }

/// WipingDialog: the flushing volumes of the plate, asked for when the sheet
/// that shows them opens. They are not part of the plate state, since nothing
/// else needs them.
public final class DescribeFlushVolumesUseCase: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, repository: any PlateRepository) {
        self.inspector = inspector
        self.repository = repository
    }

    public func callAsFunction() async -> FlushVolumesOutcome {
        let state = repository.state.value
        guard let profiles = state.profiles else { return .failure(FlushVolumesOutcome.Failure(message: "No printer is set up")) }
        return await inspector.describeFlushVolumes(plate: state.objects.map { $0.placed() }, profiles: profiles, plateSettings: state.plateSettings)
    }
}

/// open_flushing_dialog(): the volumes the dialog submits are written into the
/// project, which the app keeps among the settings of the plate. G-code sliced
/// before no longer applies, since the print changes with them.
public final class SetFlushVolumesUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ matrix: [Double], _ multipliers: [Double]) {
        repository.update { state in
            if state.busy { return }
            // WipingDialog's OK: update_project_dirty_from_presets().
            var changed = state
            changed.plateSettings = state.plateSettings.withFlushVolumes(matrix, multipliers)
            changed.result = nil
            state = changed.withOtherChanges()
        }
    }
}

/// Sidebar::auto_calc_flushing_volumes(), which the plate's changes of filaments and printer ask for.
///
/// `update`: The flushing volumes after [change] to the filament at [index]; -1 for every filament.
public typealias FlushVolumesUpdater = @Sendable (_ change: FlushVolumesChange, _ index: Int) async -> Void

// Kotlin's `: FlushVolumesUpdater`: a function type takes no conformance, so
// `update` is passed where a FlushVolumesUpdater goes.
/// Sidebar::auto_calc_flushing_volumes() where the desktop app calls it: after a
/// filament joins the plate, leaves it, gets another colour or another preset,
/// after another printer is selected, and after the long retraction settings
/// change. The engine brings the project's matrix to the plate's filaments
/// (PresetBundle::update_multi_material_filament_presets) and works out again
/// what the desktop app's "Auto flush after changing..." preference asks for;
/// the plate keeps the volumes when they changed, since they are the project's.
public final class UpdateFlushVolumesUseCase: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, repository: any PlateRepository) {
        self.inspector = inspector
        self.repository = repository
    }

    public func update(_ change: FlushVolumesChange, _ index: Int) async {
        let state = repository.state.value
        guard let profiles = state.profiles else { return }
        let outcome = await inspector.updateFlushVolumes(
            plate: state.objects.map { $0.placed() },
            profiles: profiles,
            plateSettings: state.plateSettings,
            change: change,
            index: index
        )
        guard case .success(let outcome) = outcome, outcome.updated else { return }
        repository.update { current in
            // The plate moved on to other presets meanwhile; their own change updates it.
            if current.profiles != profiles { return }
            // auto_calc_flushing_volumes() ends with update_project_dirty_from_presets().
            var changed = current
            changed.plateSettings = current.plateSettings.withFlushVolumes(outcome.volumes.matrix, outcome.volumes.multipliers)
            changed.result = nil
            current = changed.withOtherChanges()
        }
    }
}

private extension ModelSettings {
    /// flush_volumes_matrix and flush_multiplier of the project, as the plate keeps them.
    func withFlushVolumes(_ matrix: [Double], _ multipliers: [Double]) -> ModelSettings {
        ModelSettings(
            values.merging([
                flushMatrixKey: matrix.map(flushValue).joined(separator: ","),
                flushMultiplierKey: multipliers.map(flushValue).joined(separator: ","),
            ])
        )
    }
}

private func flushValue(_ value: Double) -> String { formatFixed(value, 2) }

private let flushMatrixKey = "flush_volumes_matrix"
private let flushMultiplierKey = "flush_multiplier"

extension ModelSettings {
    /// flush_volumes_matrix and flush_multiplier as the settings hold them.
    func flushVolumes() -> [String?] { [values[flushMatrixKey], values[flushMultiplierKey]] }
}

/// Sidebar::set_flushing_volume_warning(is_flush_config_modified()), which the
/// desktop app calls after its flushing dialog, after it works the volumes out
/// again and after a project loads: the engine compares the project's volumes
/// with the ones it would work out, whenever the volumes, the presets or the
/// filaments' colours change.
public final class FlushVolumesWarning: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func start() {
        applicationScope.launch {
            // map { } and distinctUntilChanged() on each state the collector
            // takes; mapLatest { }: the work for an input is cancelled by the next
            // one, which waits for it to end (transformLatest's cancel and join).
            var last: (SlicingProfileSelection?, [String?], [String]?)?
            var latest: Task<Void, Never>?
            for await state in self.repository.state.values() {
                let input = (state.profiles, state.plateSettings.flushVolumes(), state.presets?.filamentColors)
                if let last, last == input { continue }
                last = input
                latest?.cancel()
                await latest?.value
                let (profiles, _, _) = input
                latest = self.applicationScope.launch {
                    let state = self.repository.state.value
                    let modified: Bool
                    if let profiles {
                        let outcome = await self.inspector.describeFlushVolumes(
                            plate: state.objects.map { $0.placed() },
                            profiles: profiles,
                            plateSettings: state.plateSettings
                        )
                        modified = if case .success(let success) = outcome { success.volumes.modified } else { false }
                    } else {
                        modified = false
                    }
                    if Task.isCancelled { return }
                    self.repository.update { if $0.flushVolumesModified != modified { $0.flushVolumesModified = modified } }
                }
            }
            latest?.cancel()
        }
    }
}

extension ModelSettings {
    /// The settings with the flushing volumes of [current]: they are the project's
    /// (PresetBundle::project_config), which no snapshot of the plate holds.
    func withFlushVolumesOf(_ current: ModelSettings) -> ModelSettings {
        var values = self.values
        values.removeValue(forKey: flushMatrixKey)
        values.removeValue(forKey: flushMultiplierKey)
        return ModelSettings(
            values.merging(LinkedHashMap([flushMatrixKey, flushMultiplierKey].compactMap { key in current.values[key].map { (key, $0) } }))
        )
    }
}
