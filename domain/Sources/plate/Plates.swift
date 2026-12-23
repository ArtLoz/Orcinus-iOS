import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// Plater::select_plate(): another plate becomes the current one. Its settings,
/// the codes on its layers and its G-code take the plate's fields, the G-code
/// while nothing it was sliced from changed (Print::apply() on the plate's
/// print), and the objects are judged against its build volume once the engine
/// knows it (EnginePlateSync). The selection is cleared, as a click on a plate
/// deselects everything. Nothing changes while the plate is busy, an object is
/// being placed or a tool keeps a state of its own.
public final class SelectPlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ index: Int) {
        repository.update { state in
            if !state.canChangePlates || !state.plates.indices.contains(index) { return }
            // A plate picked leaves the statistics of all plates.
            if index == state.currentPlate {
                state.allPlatesStats = false
                return
            }
            var selected = state.withPlates(state.platesLeft(), index)
            selected.selectedInstances = []
            selected.selectedPart = nil
            selected.selectedRange = nil
            selected.allPlatesStats = false
            state = selected
        }
    }
}

/// The toolbar's "Add plate" (Plater::priv::on_action_add_plate): the undo
/// stack takes "add partplate", PartPlateList::create_plate() adds a plate
/// after the last one, and it becomes the current one. When the plates need
/// another column, every plate moves to its place in the new rows and the
/// objects standing on it move with it (update_all_plates_pos_and_size). At most
/// PartPlateList::MAX_PLATES_COUNT plates.
public final class AddPlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction() {
        repository.update { state in
            let grid = state.plateGrid
            let count = state.plates.count
            guard state.canAddPlate, let grid else { return }
            let moves = if PlateGrid.columns(count + 1) != PlateGrid.columns(count) {
                (0..<count).map { index in grid.originOf(index, count + 1) - grid.originOf(index, count) }
            } else {
                [Point2]()
            }
            var added = state.recorded()
            added.objects = state.objectsMoved(moves, unprintable: nil)
            state = added.withPlates(state.platesLeft() + [PartPlate()], count)
        }
    }
}

/// The Edit menu's "Duplicate Current Plate" (PartPlateList::duplicate_plate()):
/// a plate joins after the last one, as "Add plate" adds it, and every object
/// with a copy on the current plate is copied with all its copies, moved by the
/// distance between the two plates. The current plate stays current. Each
/// object goes once, where the desktop app copies it once for each of its
/// copies on the plate.
public final class DuplicatePlateUseCase: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(
        inspector: any PlateInspector,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction() {
        var request: CopyRequest?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            guard state.canAddPlate, let profiles, !state.objects.contains(where: { $0.placing }) else { return }
            let sources = state.objects.filter { plateObject in plateObject.instances.contains { state.plateOf($0) == state.currentPlate } }
            request = CopyRequest(plate: state.objects, sources: sources, profiles: profiles)
            state.editing = true
            state.problem = nil
        }
        guard let copy = request else { return }
        applicationScope.launch { [self] in
            _ = await copyObjects(inspector, sceneFiles, repository, copy, 1, .keep) { state, added in state.withDuplicatedPlate(added) }
            // A plate without objects is duplicated as an empty plate.
            if copy.sources.isEmpty { repository.update { $0 = $0.withDuplicatedPlate([]) } }
        }
    }
}

// Kotlin declares withDuplicatedPlate() inside DuplicatePlateUseCase, which a
// Swift class cannot hold as an extension of PlateState.
private extension PlateState {
    func withDuplicatedPlate(_ added: [PlateObject]) -> PlateState {
        guard let grid = plateGrid else { return self }
        let count = plates.count
        if count >= PlateGrid.maxPlates { return self }
        // create_plate(): the plates move to the rows of one more plate, with their objects.
        let moves = if PlateGrid.columns(count + 1) != PlateGrid.columns(count) {
            (0..<count).map { index in grid.originOf(index, count + 1) - grid.originOf(index, count) }
        } else {
            [Point2]()
        }
        // The copies stand where their objects stood: they go to the new plate.
        let offset = grid.originOf(count, count + 1) - grid.originOf(currentPlate, count)
        let moved = added.map { plateObject in
            plateObject.withInstances(
                plateObject.instances.map { instance in
                    var instance = instance
                    instance.inspection = instance.inspection.movedBy(offset.x, offset.y)
                    return instance
                }
            )
        }
        var duplicated = recorded()
        duplicated.objects = objectsMoved(moves, unprintable: nil) + moved
        duplicated.editing = false
        return duplicated.withPlates(platesLeft() + [PartPlate()], currentPlate)
    }
}

/// The plate's "Remove current plate (if not last one)" (Plater::delete_plate):
/// the undo stack takes "delete partplate", and PartPlateList::delete_plate()
/// sends the objects on the plate where no plate is (compute_origin_for_unprintable),
/// moves every later plate one place back with its objects, and all of them
/// when the plates need a column less. The plate's wipe tower position goes
/// with it; the codes on the layers stay with the plate indexes, as
/// Model::plates_custom_gcodes keeps them. The plate before the deleted one
/// becomes current when the current one was deleted or came after it.
public final class DeletePlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ index: Int) {
        repository.update { state in
            if !state.canDeletePlate || !state.plates.indices.contains(index) { return }
            state = state.recorded().withPlateDeleted(index) ?? state
        }
    }
}

/// The plate's "Lock current plate" and "Unlock current plate"
/// (PartPlateList::lock_plate), which the undo stack takes as "lock partplate":
/// arranging and orienting every plate leave a locked plate's objects alone.
public final class LockPlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ index: Int) {
        repository.update { state in
            if !state.canChangePlates || !state.plates.indices.contains(index) { return }
            let plates = state.plates.enumerated().map { at, plate in
                var plate = plate
                if at == index { plate.locked = !plate.locked }
                return plate
            }
            var locked = state.recorded()
            locked.plates = plates
            state = locked
        }
    }
}

/// PlateNameEditDialog's OK (PartPlate::set_plate_name): the plate takes the
/// name, at most 250 characters as the dialog's field holds, which the view
/// writes over it and the G-code's file name follows.
public final class RenamePlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ index: Int, _ name: String) {
        repository.update { state in
            if !state.canChangePlates || !state.plates.indices.contains(index) { return }
            let plates = state.plates.enumerated().map { at, plate in
                var plate = plate
                if at == index { plate.name = name.take(Self.maxPlateName) }
                return plate
            }
            state.plates = plates
        }
    }

    /// The length PlateNameEditDialog's field takes.
    public static let maxPlateName = 250
}

/// The plate's "Move plate to the front": the undo stack takes "move plate to
/// the front", and PartPlateList::move_plate_to_index() puts the plate first,
/// the ones before it one place back, each with the objects on it; the plate
/// becomes the current one. Its settings go with it, the wipe tower positions
/// and the codes on the layers stay with the plate indexes, as the project
/// config and Model::plates_custom_gcodes keep them.
public final class MovePlateToFrontUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ index: Int) {
        repository.update { state in
            let grid = state.plateGrid
            let count = state.plates.count
            guard state.canChangePlates, index > 0, index < count, let grid else { return }
            // The new place of every plate.
            let places = (0..<count).map { plate in plate == index ? 0 : plate < index ? plate + 1 : plate }
            let moves = (0..<count).map { plate in grid.originOf(places[plate], count) - grid.originOf(plate, count) }
            let left = state.platesLeft()
            let plates = (0..<count).map { at in
                var moved = left[places.firstIndex(of: at)!]
                moved.settings = moved.settings.withWipeTowerOf(left[at].settings)
                moved.layerGcodes = left[at].layerGcodes
                return moved
            }
            var front = state.recorded()
            front.objects = state.objectsMoved(moves, unprintable: nil)
            state = front.withPlates(plates, 0)
        }
    }
}

/// The plate's "Auto orient objects on current plate" and "Arrange objects on
/// current plate" (Plater::select_plate_by_hover_id, actions 2 and 3): the
/// plate becomes the current one, and once the engine knows it, OrientJob or
/// ArrangeJob works on it (prepare_partplate). A locked or empty plate is left
/// as it is.
public final class PlateJobsUseCase: Sendable {
    private let repository: any PlateRepository
    private let selectPlate: SelectPlateUseCase
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let applicationScope: AppScope

    public init(
        repository: any PlateRepository,
        selectPlate: SelectPlateUseCase,
        placePlateObjects: PlacePlateObjectsUseCase,
        applicationScope: AppScope
    ) {
        self.repository = repository
        self.selectPlate = selectPlate
        self.placePlateObjects = placePlateObjects
        self.applicationScope = applicationScope
    }

    public func orient(_ index: Int) {
        onPlate(index, .plateLockedOrient) { [placePlateObjects] state in
            // prepare_partplate(): an object takes the part of its last copy, as the loop over the copies leaves the flag.
            let selected = Set(
                state.objects
                    .filter { plateObject in plateObject.instances.last.flatMap { state.plateOf($0) } == index }
                    .map { $0.mesh }
            )
            placePlateObjects(.autoOrient(PlateManipulation.AutoOrient(selected: selected)), skipLockedPlates: false)
        }
    }

    public func arrange(_ index: Int) {
        onPlate(index, .plateLockedArrange) { [placePlateObjects] state in
            placePlateObjects(.arrangePlate(PlateManipulation.ArrangePlate(settings: state.currentArrangeSettings)))
        }
    }

    /// The plate's icon selects it; the job then leaves an empty plate alone
    /// and warns on a locked one ([locked]), as prepare_partplate() does.
    private func onPlate(_ index: Int, _ locked: PlateProblemKind, _ job: @escaping @Sendable (PlateState) -> Void) {
        let state = repository.state.value
        if !state.plates.indices.contains(index) { return }
        selectPlate(index)
        applicationScope.launch { [self] in
            guard let ready = await repository.settledOn(index) else { return }
            if !ready.copies().contains(where: { ready.plateOf($0) == index }) {
                return
            } else if ready.plates[index].locked {
                repository.update { $0.problem = PlateProblem(kind: locked) }
            } else {
                job(ready)
            }
        }
    }
}

extension PlateRepository {
    /// The state once the plate at [index] is current, the engine knows it and its
    /// objects are judged against its build volume; null when it does not come
    /// within PLATE_WAIT_MILLIS.
    func settledOn(_ index: Int) async -> PlateState? {
        await withTimeoutOrNull(.milliseconds(plateWaitMillis)) { [self] in
            try await state.first { $0.currentPlate == index && !$0.busy && !$0.objects.contains(where: { $0.placing }) }
        }
    }
}

/// How long a job waits for the engine to know the plate.
private let plateWaitMillis: Int64 = 10_000

/// Tells the engine the current plate and the number of plates whenever they
/// change, so that its requests judge, place and slice on the plate the app
/// shows (PartPlateList::select_plate() and Plater::priv::update_print_volume_state()).
/// The plate is busy until the engine knows; then the objects are judged
/// against the build volume of the current plate.
public final class EnginePlateSync: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let applicationScope: AppScope

    public init(
        inspector: any PlateInspector,
        repository: any PlateRepository,
        placePlateObjects: PlacePlateObjectsUseCase,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.applicationScope = applicationScope
    }

    public func start() {
        applicationScope.launch { [self] in
            for await plate in repository.state.changes(of: { EnginePlate(index: $0.currentPlate, count: $0.plates.count) }) {
                await tell(plate)
            }
        }
    }

    private func tell(_ plate: EnginePlate) async {
        // Kotlin catches an exception of selectPlate(), which the Swift port
        // throws none of: a new engine process is told the plate by the adapter
        // before any request reaches it.
        await inspector.selectPlate(index: plate.index, count: plate.count)
        placePlateObjects.judgeOn(plate)
    }
}

extension PlateState {
    /// PartPlateList::delete_plate() of the plate at [index]: its objects go where
    /// no plate is (compute_origin_for_unprintable), every later plate moves one
    /// place back with its objects, and all of them when the plates need a column
    /// less. Its wipe tower position goes with it; the codes on the layers stay
    /// with the plate indexes, as Model::plates_custom_gcodes keeps them. The plate
    /// before the deleted one becomes current when the current one was deleted or
    /// came after it. Null for the last plate.
    func withPlateDeleted(_ index: Int) -> PlateState? {
        guard let grid = plateGrid else { return nil }
        let count = plates.count
        if count <= 1 || !plates.indices.contains(index) { return nil }
        let moves = (0..<count).map { plate in
            if plate == index {
                grid.unprintableOrigin(count - 1) - grid.originOf(plate, count)
            } else if plate > index {
                grid.originOf(plate - 1, count - 1) - grid.originOf(plate, count)
            } else {
                grid.originOf(plate, count - 1) - grid.originOf(plate, count)
            }
        }
        let unprintable = grid.unprintableOrigin(count - 1) - grid.unprintableOrigin(count)
        let left = platesLeft()
        let kept = left.enumerated().filter { plate, _ in plate != index }.map(\.element)
            .enumerated().map { plate, plateLeft in
                var plateLeft = plateLeft
                plateLeft.layerGcodes = left[plate].layerGcodes
                return plateLeft
            }
        let current = if currentPlate == index && index == 0 {
            0
        } else if currentPlate >= index {
            currentPlate - 1
        } else {
            currentPlate
        }
        var deleted = self
        deleted.objects = objectsMoved(moves, unprintable: unprintable)
        return deleted.withPlates(kept, current)
    }

    /// ArrangeJob::finalize() after arranging every plate: plates are added up to
    /// the [count] the arrangement needed (PartPlateList::create_plate), then
    /// rebuild_plates_after_arrangement() deletes the plates at the end without
    /// objects, or without printable ones, passing over locked plates, down to the
    /// first plate.
    func withArrangedPlates(_ count: Int) -> PlateState {
        var state = count > plates.count ? withPlates(platesLeft() + (0..<(count - plates.count)).map { _ in PartPlate() }, currentPlate) : self
        for index in stride(from: state.plates.count - 1, through: 1, by: -1) {
            let onPlate = state.copies().filter { state.plateOf($0) == index }
            if !onPlate.contains(where: { $0.printable }) {
                state = state.withPlateDeleted(index) ?? state
            } else if state.plates[index].locked {
                continue
            } else {
                break
            }
        }
        return state
    }
}

extension PlateState {
    /// Plater::can_add_plate(): fewer plates than PartPlateList::MAX_PLATES_COUNT, and nothing else going on.
    public var canAddPlate: Bool { canChangePlates && plates.count < PlateGrid.maxPlates && plateGrid != nil }

    /// Plater::can_delete_plate(): more than one plate.
    public var canDeletePlate: Bool { canChangePlates && plates.count > 1 && plateGrid != nil }

    var canChangePlates: Bool {
        !busy && !slicingAll && !objects.contains(where: { $0.placing }) && history.beforeTool == nil && simplifyTarget == nil
    }

    /// The plates as they are now, the current one with what its G-code was sliced from, as another becomes current.
    func platesLeft() -> [PartPlate] {
        partPlates().enumerated().map { index, plate in
            var plate = plate
            if index == currentPlate { plate.basis = result.map { _ in sliceBasis() } }
            return plate
        }
    }

    /// The state with [plates] and the one at [index] current: its settings, with
    /// the project's flushing volumes, its layer codes, and its G-code while
    /// nothing it was sliced from changed.
    func withPlates(_ plates: [PartPlate], _ index: Int) -> PlateState {
        let current = plates[index]
        let applies = current.result != nil && (current.basis == nil || current.basis == sliceBasis())
        var state = self
        state.plates = plates
        state.currentPlate = index
        state.plateSettings = current.settings.withFlushVolumesOf(plateSettings)
        state.layerGcodes = current.layerGcodes
        state.result = applies ? current.result : nil
        return state
    }

    /// What G-code sliced now would be sliced from besides the plate itself.
    func sliceBasis() -> SliceBasis {
        SliceBasis(
            objects: objects.map { $0.placed() },
            profiles: profiles,
            presetValues: presetValues(),
            filamentColors: presets?.filamentColors ?? [],
            flushVolumes: plateSettings.flushVolumes(),
            extruderCards: presets?.extruderCards ?? []
        )
    }

    /// The values of the edited presets, which the desktop app reloads the scene after every change of.
    func presetValues() -> [[String]?] {
        presetTabs.map { kind in settingsTabs[kind]?.settings?.settings.map { $0.value } }
    }
}

/// The tabs of the presets the plate is sliced and its tower described with.
private let presetTabs: [PresetKind] = [.print, .filament, .printer]

private extension PlateState {
    /// PartPlate::set_pos_and_size() with its instances: every copy moves as the
    /// plate it stands on moves ([moves], by plate), and a copy on no plate as the
    /// area for them does ([unprintable]); by whole millimetres, as the desktop app
    /// moves them.
    func objectsMoved(_ moves: [Point2], unprintable: Point2?) -> [PlateObject] {
        if moves.isEmpty && unprintable == nil { return objects }
        return objects.map { plateObject in
            plateObject.withInstances(
                plateObject.instances.map { instance in
                    let move = plateOf(instance).flatMap { moves.getOrNull($0) } ?? unprintable
                    guard let move else { return instance }
                    var instance = instance
                    instance.inspection = instance.inspection.moved(move.x.toInt(), move.y.toInt())
                    return instance
                }
            )
        }
    }
}

private extension ModelInspection {
    /// The copy shifted by [dx] and [dy] on the plate.
    func moved(_ dx: Int, _ dy: Int) -> ModelInspection {
        if dx == 0 && dy == 0 { return self }
        var columns = placement.columns
        columns[12] += Double(dx)
        columns[13] += Double(dy)
        var moved = self
        moved.placement = Transform3(columns: columns)
        moved.boxCenter.x = boxCenter.x + Double(dx)
        moved.boxCenter.y = boxCenter.y + Double(dy)
        moved.boundingSphere.center.x = boundingSphere.center.x + Double(dx)
        moved.boundingSphere.center.y = boundingSphere.center.y + Double(dy)
        return moved
    }
}

private extension Point2 {
    static func - (lhs: Point2, rhs: Point2) -> Point2 { Point2(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
}

private extension ModelSettings {
    /// The settings with the wipe tower position of [other] (wipe_tower_x and wipe_tower_y of the project, by plate index).
    func withWipeTowerOf(_ other: ModelSettings) -> ModelSettings {
        ModelSettings(
            values.filter { !Self.wipeTowerKeys.contains($0.key) }
                .merging(other.values.filter { Self.wipeTowerKeys.contains($0.key) })
        )
    }

    // Kotlin's file-private WIPE_TOWER_KEYS, kept with the function that reads
    // it: PlateUseCases.kt has a WIPE_TOWER_KEYS of its own, which its Swift
    // split makes internal, and Swift takes a private constant of the same name
    // at file scope for its redeclaration.
    static let wipeTowerKeys: Set<String> = ["wipe_tower_x", "wipe_tower_y"]
}

/// PlateSettingsDialog's OK for the current plate (Plater::open_platesettings_dialog):
/// the plate takes the bed type, print sequence, filament sequences and spiral
/// vase mode chosen. Enabling spiral vase mode on a plate that does not print
/// in it yet (PartPlate::set_spiral_vase_mode) needs the user's agreement to
/// the settings it asks for ([vaseSettingsAgreed]), which the objects on the
/// plate then take (set_vase_mode_related_object_config); without it the mode
/// stays as it was. G-code sliced before no longer applies once the plate
/// prints differently.
public final class SetPlateSettingsUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) {
        repository.update { closing in
            closing.layerSequencePrompt = false
            let state = closing
            if !state.canChangePlates { return }
            let before = state.plateSettings.plateSettingsChoice()
            let enabling = choice.spiralMode == true && !state.spiralVaseMode()
            let spiral = if choice.spiralMode == true && !enabling {
                // get_spiral_vase_mode(): a plate that already prints in the mode keeps its settings as they are.
                before.spiralMode
            } else if enabling && !vaseSettingsAgreed {
                before.spiralMode
            } else {
                choice.spiralMode
            }
            var chosen = choice
            chosen.spiralMode = spiral
            let settings = state.plateSettings.withPlateSettingsChoice(chosen)
            let objects = enabling && vaseSettingsAgreed ? state.objectsForSpiralVase() : state.objects
            if settings == state.plateSettings && objects == state.objects { return }
            closing.plateSettings = settings
            closing.objects = objects
            closing.result = nil
        }
    }

    /// The dialog closed without OK.
    public func cancel() {
        repository.update { state in if state.layerSequencePrompt { state.layerSequencePrompt = false } }
    }
}

extension PlateState {
    /// PartPlate::get_spiral_vase_mode() of the current plate: its own, or the process preset's.
    public func spiralVaseMode() -> Bool {
        plateSettings.plateSettingsChoice().spiralMode ?? (presetValue(.print, "spiral_mode") == "1")
    }

    /// PartPlate::get_bed_type() of the current plate as PartPlate::render_logo()
    /// takes it: its own plate type, or for btDefault the project's (curr_bed_type).
    public func currentBedType() -> String? {
        plateSettings.plateSettingsChoice().bedType.flatMap { $0 != "Default Plate" ? $0 : nil } ?? presets?.bedType
    }

    /// A value of the edited preset of [kind], as its tab shows it.
    public func presetValue(_ kind: PresetKind, _ key: String) -> String? {
        settingsTabs[kind]?.settings?.settings.first { $0.key == key }?.value
    }
}

private extension PlateState {
    /// PartPlate::set_vase_mode_related_object_config(): the objects on the current
    /// plate take the settings spiral vase mode needs.
    func objectsForSpiralVase() -> [PlateObject] {
        objects.map { plateObject in
            !plateObject.instances.contains(where: { plateOf($0) == currentPlate }) ? plateObject : withVaseModeSettings(plateObject)
        }
    }

    /// set_vase_mode_related_object_config() of one object: it takes the settings
    /// spiral vase mode needs where the process preset, or the object itself, has
    /// others.
    func withVaseModeSettings(_ plateObject: PlateObject) -> PlateObject {
        let applying = vaseModeSettings.filter { key, value in presetValue(.print, key) != value }
        let own = vaseModeSettings.filter { key, value in plateObject.settings.values[key].map { $0 != value } == true }
        return plateObject.withSettings(ModelSettings(plateObject.settings.values.merging(applying).merging(own)))
    }
}

extension PlateState {
    /// PartPlateList::notify_instance_update() of the copy [instance] of the object
    /// with the [mesh] file, which stood as [before] (null for an object just added,
    /// add_object_to_list()'s is_new): a copy that no longer crosses the plate it
    /// stood on joins the first plate it crosses. When that plate's own settings
    /// print in spiral vase mode and the object's own settings are not the mode's
    /// (is_object_config_compatible_with_spiral_vase()), the object takes them
    /// (set_vase_mode_related_object_config()); an object that stood on the plates
    /// before is told so first (show_spiral_mode_settings_dialog(true), which only
    /// informs), a new one is not.
    func joiningPlate(_ mesh: ScenePath, _ instance: Int, _ before: PlateInstance?) -> PlateState {
        guard let plateObject = objects.withMesh(mesh) else { return self }
        guard let copy = plateObject.instances.getOrNull(instance) else { return self }
        guard let grid = plateGrid else { return self }
        guard let height = plate?.geometry.printableHeight else { return self }
        let origins = plateOrigins()
        let stood = before.flatMap { plateOf($0) }
        if let stood, grid.intersects(copy.inspection, origins[stood], height) { return self }
        guard let joined = plateOf(copy) else { return self }
        let spiral = partPlates().getOrNull(joined)?.settings.plateSettingsChoice().spiralMode == true
        if !spiral || plateObject.settings.compatibleWithSpiralVase() { return self }
        var vased = self
        vased.objects = objects.replaced(withVaseModeSettings(plateObject))
        if before == nil { return vased }
        vased.plateNotices = vased.plateNotices + [spiralModeSettings(presets?.i3Structure == true)]
        return vased
    }

    /// notify_instance_update() of the first copy of every object of [added], each just added.
    func joiningPlates(_ added: [PlateObject]) -> PlateState { added.reduce(self) { state, plateObject in state.joiningPlate(plateObject.mesh, 0, nil) } }
}

private extension ModelSettings {
    /// is_object_config_compatible_with_spiral_vase(): the object's own settings
    /// hold each value spiral vase mode needs. ensure_vertical_shell_thickness is
    /// read as a bool where this version keeps an enum, so it never holds.
    func compatibleWithSpiralVase() -> Bool {
        func holds(_ key: String, _ value: (String) -> Bool) -> Bool { values[key].map(value) == true }
        return holds("wall_loops") { $0 == "1" } &&
            holds("top_shell_layers") { $0 == "0" } &&
            holds("sparse_infill_density") { Double($0.hasSuffix("%") ? String($0.dropLast()) : $0) == 0.0 } &&
            holds("enable_support") { $0 == "0" } &&
            holds("enforce_support_layers") { $0 == "0" } &&
            holds("ensure_vertical_shell_thickness") { $0 == "1" } &&
            holds("detect_thin_wall") { $0 == "0" } &&
            holds("timelapse_type") { $0 == "0" }
    }
}

/// ConfigManipulation::show_spiral_mode_settings_dialog() of an object's
/// settings: what spiral vase mode needs, and on an I3 printer that it makes
/// no timelapse; it only informs.
private func spiralModeSettings(_ i3: Bool) -> SettingsDialog {
    SettingsDialog(
        id: "spiral_mode",
        icon: .warning,
        title: [],
        text: [
            OrcaText(
                msgid: "Spiral mode only works when wall loops is 1, support is disabled, clumping detection by probing is disabled, " +
                    "top shell layers is 0, sparse infill density is 0 and timelapse type is traditional."
            ),
            i3 ? OrcaText(msgid: " But machines with I3 structure will not generate timelapse videos.") : nil,
        ].compactMap { $0 },
        question: false,
        yes: nil,
        no: nil
    )
}

/// The settings of set_vase_mode_related_object_config(), as a project writes them.
private let vaseModeSettings: LinkedHashMap<String, String> = [
    "wall_loops": "1",
    "top_shell_layers": "0",
    "sparse_infill_density": "0%",
    "enable_support": "0",
    "enforce_support_layers": "0",
    "detect_thin_wall": "0",
    "timelapse_type": "0",
    "overhang_reverse": "0",
]

/// The plate menu of the object list (MenuFactory::create_plate_menu) for the
/// current plate: "Select All" takes the objects the list shows under it
/// (Selection::add_curr_plate), "Select All Plates" every object
/// (Selection::add_all), and "Delete All" the objects whose first copy stands
/// on it, as one step of Undo (Selection::remove_curr_plate), which asks about
/// a part of a cut as deleting the selection does.
public final class PlateObjectsUseCase: Sendable {
    private let repository: any PlateRepository
    private let deletePlateObject: DeletePlateObjectUseCase

    public init(repository: any PlateRepository, deletePlateObject: DeletePlateObjectUseCase) {
        self.repository = repository
        self.deletePlateObject = deletePlateObject
    }

    public func selectCurrentPlate() { select { state in state.objects.filter { state.listPlateOf($0) == state.currentPlate } } }

    public func selectAll() { select { state in state.objects } }

    public func deleteCurrentPlate() {
        var deleted: [PlateObject] = []
        repository.update { state in
            deleted = []
            if state.busy { return }
            deleted = state.objects.filter { plateObject in plateObject.instances.first.flatMap { state.plateOf($0) } == state.currentPlate }
            if deleted.isEmpty { return }
            // The selection becomes the plate's objects, which then go (Selection::erase()).
            state.selectedInstances = LinkedHashSet(
                deleted.flatMap { plateObject in plateObject.instances.indices.map { PlateInstanceId(mesh: plateObject.mesh, instance: $0) } }
            )
            state.selectedPart = nil
            state.selectedRange = nil
        }
        if !deleted.isEmpty { deletePlateObject.all(deleted.map { $0.mesh }) }
    }

    /// The Edit menu's "Delete all" (Plater::priv::delete_all_objects_from_model()):
    /// every object of every plate goes as one step of Undo ("Delete All
    /// Objects"), with the codes on the layers of every plate and the PA
    /// pattern; the plates stay. It asks nothing.
    public func deleteAll() {
        repository.update { state in
            if state.busy || state.objects.isEmpty { return }
            var emptied = state.recorded()
            emptied.objects = []
            emptied.selectedInstances = []
            emptied.selectedPart = nil
            emptied.selectedRange = nil
            emptied.plates = state.plates.map { plate in
                var plate = plate
                plate.layerGcodes = []
                plate.result = nil
                return plate
            }
            emptied.layerGcodes = []
            emptied.paPattern = nil
            emptied.result = nil
            state = emptied
        }
    }

    private func select(_ objects: (PlateState) -> [PlateObject]) {
        repository.update { state in
            let copies = LinkedHashSet(
                objects(state).flatMap { plateObject in
                    plateObject.instances.indices.map { PlateInstanceId(mesh: plateObject.mesh, instance: $0) }
                }
            )
            state.selectedInstances = copies
            state.selectedPart = nil
            state.selectedRange = nil
        }
    }
}
