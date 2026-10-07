// Port of :domain plate/ObjectCopies.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// The arrange options window (_render_arrange_menu): the settings every
/// arrangement of the plate takes, those of the process preset's print
/// sequence (GLCanvas3D::get_arrange_settings()), which the app configuration
/// keeps in its [arrange] section under the desktop app's keys.
public final class SetArrangeSettingsUseCase: Sendable {
    private let repository: PlateRepository
    private let store: AppConfigStore?
    private let applicationScope: AppScope?

    public init(repository: PlateRepository, store: AppConfigStore? = nil, applicationScope: AppScope? = nil) {
        self.repository = repository
        self.store = store
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ settings: ArrangeSettings) { apply(settings, savesCalibrationRegion: true) }

    /// Its Reset: the default options, aligned to the Y axis on an i3 printer;
    /// "Avoid extrusion calibration region" is on again but stays as the app
    /// configuration kept it.
    public func reset() {
        let i3 = repository.state.value.presets?.i3Structure == true
        apply(ArrangeSettings(alignToYAxis: i3), savesCalibrationRegion: false)
    }

    /// The window over a printer without the lidar shows no "Avoid extrusion
    /// calibration region" and turns it off in the options in use, which the
    /// app configuration does not keep.
    public func withoutCalibrationRegion() {
        repository.update { state in
            var settings = state.currentArrangeSettings
            if settings.avoidExtrusionCaliRegion {
                settings.avoidExtrusionCaliRegion = false
                state = state.withArrangeSettings(settings)
            }
        }
    }

    private func apply(_ settings: ArrangeSettings, savesCalibrationRegion: Bool) {
        var kept: (ArrangeSettings, Bool, Bool)?
        repository.update { state in
            var clamped = settings
            clamped.distance = Swift.min(Swift.max(settings.distance, 0.0), Self.maxArrangeDistance)
            // Its check box writes the option when it changes it.
            let region = savesCalibrationRegion && clamped.avoidExtrusionCaliRegion != state.currentArrangeSettings.avoidExtrusionCaliRegion
            kept = (clamped, state.presets?.sequentialPrint == true, region)
            state = state.withArrangeSettings(clamped)
        }
        if let (saved, sequential, region) = kept { save(saved, sequential, region) }
    }

    /// GLCanvas3D::load_arrange_settings(): the options the app configuration kept.
    public func load() async {
        guard let store else { return }
        let outcome = await store.appConfigValues(keys: Self.loadKeys, section: Self.section)
        if Task.isCancelled { return }
        guard case .success(let success) = outcome else { return }
        let values = success.values
        // Double() stands for Kotlin's toDoubleOrNull(), which also takes an f or d suffix.
        func distance(_ key: String) -> Double? { values[key].flatMap { Double($0) } }
        func flag(_ key: String) -> Bool? { values[key].flatMap { $0.isEmpty ? nil : $0 == "1" || $0 == "true" } }
        repository.update { state in
            state.arrangeSettings.distance = distance("min_object_distance_fff") ?? state.arrangeSettings.distance
            state.arrangeSettings.enableRotation = flag("enable_rotation_fff") ?? state.arrangeSettings.enableRotation
            state.arrangeSettings.allowMultiMaterialsOnSamePlate =
                flag("allow_multi_materials_on_same_plate") ?? state.arrangeSettings.allowMultiMaterialsOnSamePlate
            state.arrangeSettings.avoidExtrusionCaliRegion = flag("avoid_extrusion_cali_region") ?? state.arrangeSettings.avoidExtrusionCaliRegion
            state.arrangeSettingsSeqPrint.distance = distance("min_object_distance_seq_print_fff") ?? state.arrangeSettingsSeqPrint.distance
            state.arrangeSettingsSeqPrint.enableRotation = flag("enable_rotation_seq_print") ?? state.arrangeSettingsSeqPrint.enableRotation
        }
    }

    /// The window writes each option it changes, under its key with the
    /// print sequence's postfix (the distance and rotation of by-object
    /// printing go under keys load_arrange_settings() does not read, as in
    /// the desktop app).
    private func save(_ settings: ArrangeSettings, _ sequential: Bool, _ savesCalibrationRegion: Bool) {
        guard let store else { return }
        guard let scope = applicationScope else { return }
        let postfix = sequential ? "_fff_seq_print" : "_fff"
        scope.launch {
            // Kotlin's CancellationException stops the writes that follow.
            _ = await store.setAppConfigValue(key: "min_object_distance\(postfix)", value: Self.formatDistance(settings.distance), section: Self.section)
            if Task.isCancelled { return }
            _ = await store.setAppConfigValue(key: "enable_rotation\(postfix)", value: settings.enableRotation ? "1" : "0", section: Self.section)
            if Task.isCancelled { return }
            _ = await store.setAppConfigValue(
                key: "allow_multi_materials_on_same_plate",
                value: settings.allowMultiMaterialsOnSamePlate ? "1" : "0",
                section: Self.section
            )
            if Task.isCancelled { return }
            _ = await store.setAppConfigValue(key: "align_to_y_axis", value: settings.alignToYAxis ? "1" : "0", section: Self.section)
            if Task.isCancelled { return }
            if savesCalibrationRegion {
                _ = await store.setAppConfigValue(
                    key: "avoid_extrusion_cali_region",
                    value: settings.avoidExtrusionCaliRegion ? "1" : "0",
                    section: Self.section
                )
            }
        }
    }

    /// The arrange options' spacing slider ends at 100 mm.
    private static let maxArrangeDistance = 100.0

    private static let section = "arrange"

    private static let loadKeys = [
        "min_object_distance_fff",
        "min_object_distance_seq_print_fff",
        "enable_rotation_fff",
        "enable_rotation_seq_print",
        "allow_multi_materials_on_same_plate",
        "avoid_extrusion_cali_region",
    ]

    /// float_to_string_decimal_point(): the shortest decimal that reads back.
    // Float's description stands for Java's Float.toString(), which writes
    // below 0.001 in its exponent form ("1.0E-4") where Swift writes "0.0001".
    private static func formatDistance(_ value: Double) -> String {
        let text = String(Float(value))
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}

/// The clone dialog's OK (CloneDialog): Selection::copy_to_clipboard() of the
/// [copies] and paste_from_clipboard() [count] times. Each paste puts a new
/// object for every cloned one into the empty cell of the plate nearest to it
/// and selects them, and with [arrange] ("Auto arrange plate after cloning")
/// the plate is arranged afterwards, as ArrangeJob from the menu arranges it.
public final class ClonePlateObjectsUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let applicationScope: AppScope

    public init(
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        repository: PlateRepository,
        placePlateObjects: PlacePlateObjectsUseCase,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ copies: LinkedHashSet<PlateInstanceId>, _ count: Int, _ arrange: Bool) {
        var request: CopyRequest?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            // Selection::copy_to_clipboard(): the clones are no part of a cut.
            let sources = state.objects.copiesOf(copies).map { $0.withCutId(nil) }
            guard !state.busy, let profiles, count > 0, !sources.isEmpty, !state.objects.contains(where: \.placing) else { return }
            request = CopyRequest(plate: state.objects, sources: sources, profiles: profiles)
            state.editing = true
            state.problem = nil
        }
        guard let copy = request else { return }
        applicationScope.launch { [self] in
            let added = await copyObjects(inspector, sceneFiles, repository, copy, count, .paste) { state, added in
                // Every paste selects its objects, so the last one's stay selected.
                var pasted = state.recorded()
                pasted.objects = state.objects + added
                pasted.selectedInstances = Array(added.suffix(copy.sources.count)).allCopies()
                pasted.selectedPart = nil
                pasted.selectedRange = nil
                // G-code sliced before no longer applies once more objects print.
                pasted.result = nil
                return pasted.joiningPlates(added)
            }
            if !added.isEmpty && arrange {
                placePlateObjects(.arrangePlate(PlateManipulation.ArrangePlate(settings: repository.state.value.currentArrangeSettings)))
            }
        }
    }
}

/// ObjectList::split_instances(), "Set as an individual object": the chosen
/// [instances] of the object with the [mesh] file leave it as one new object
/// (instances_to_separated_object), or, when they are all of its copies, every
/// copy but the first becomes an object of its own, the last one first
/// (instances_to_separated_objects). The object keeps its other copies and is
/// selected, as the object list selects it once their rows are gone.
public final class SeparatePlateInstancesUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath, _ instances: Set<Int>) {
        var request: CopyRequest?
        var kept: PlateObject?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(mesh)
            // Plater::can_set_instance_to_object(): an object with more than one copy.
            guard !state.busy, let profiles, let target, !target.placing, target.instances.count > 1,
                  !instances.isEmpty, !instances.contains(where: { !target.instances.indices.contains($0) })
            else { return }
            let all = instances.count == target.instances.count
            let sources = if all {
                stride(from: target.instances.count - 1, through: 1, by: -1).map { target.withInstances([target.instances[$0]]) }
            } else {
                [target.withInstances(target.instances.enumerated().filter { instances.contains($0.offset) }.map(\.element))]
            }
            kept = target.withInstances(
                all ? Array(target.instances.prefix(1)) : target.instances.enumerated().filter { !instances.contains($0.offset) }.map(\.element)
            )
            request = CopyRequest(plate: state.objects, sources: sources, profiles: profiles)
            state.editing = true
            state.problem = nil
        }
        guard let copy = request else { return }
        guard let remaining = kept else { return }
        applicationScope.launch { [self] in
            _ = await copyObjects(inspector, sceneFiles, repository, copy, 1, .keep) { state, added in
                var separated = state.recorded()
                separated.objects = state.objects.replaced(remaining) + added
                separated.selectedInstances = [remaining].allCopies()
                separated.selectedPart = nil
                separated.selectedRange = nil
                separated.result = nil
                return separated
            }
        }
    }

    /// "Set as an individual object" of the menu over the copy [id]
    /// (ObjectList::split_instances() of the selection): the copies of its
    /// object the selection holds when it holds that copy and no other
    /// object's, every copy of a whole object becoming an object of its own;
    /// the copy alone otherwise.
    public func overCopy(_ id: PlateInstanceId) {
        let selected = repository.state.value.selectedInstances
        let copies: Set<Int> = if selected.contains(id) && selected.allSatisfy({ $0.mesh == id.mesh }) { Set(selected.map(\.instance)) } else { [id.instance] }
        callAsFunction(id.mesh, copies)
    }
}

/// "Fill bed with instances", also the clone dialog's Fill: FillBedJob adds
/// copies of the object with the [mesh] file, modelled on its copy [instance]
/// (null for the whole object), while the free area of the plate holds more,
/// and then arranges the plate.
public final class FillBedWithInstancesUseCase: Sendable {
    private let repository: PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let applicationScope: AppScope?

    public init(repository: PlateRepository, placePlateObjects: PlacePlateObjectsUseCase, applicationScope: AppScope? = nil) {
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath, _ instance: Int? = nil) {
        let state = repository.state.value
        guard let target = state.objects.withMesh(mesh) else { return }
        // Plater::can_increase_instances()
        if !target.instances.allSatisfy(\.printable) { return }
        // FillBedJob::prepare(): select_plate_by_obj() of the copy (the first
        // for the whole object) makes its plate the current one first.
        let plate = target.instances.getOrNull(instance ?? 0).flatMap { state.plateOf($0) }
        let scope = applicationScope
        guard let plate, plate != state.currentPlate, let scope, state.canChangePlates else {
            placePlateObjects(.fillBed(PlateManipulation.FillBed(mesh: mesh, instance: instance, settings: state.currentArrangeSettings)))
            return
        }
        repository.update { $0 = $0.withPlates($0.platesLeft(), plate) }
        scope.launch { [self] in
            // The engine knows the plate before the job starts on it.
            guard let ready = try? await repository.state.first(where: { !$0.busy }) else { return }
            if Task.isCancelled { return }
            if ready.currentPlate == plate {
                placePlateObjects(.fillBed(PlateManipulation.FillBed(mesh: mesh, instance: instance, settings: ready.currentArrangeSettings)))
            }
        }
    }
}

/// What copy_objects() is asked for: the plate as it was, the objects copied, and the presets.
struct CopyRequest: Hashable, Sendable {
    var plate: [PlateObject]
    var sources: [PlateObject]
    var profiles: SlicingProfileSelection

    init(plate: [PlateObject], sources: [PlateObject], profiles: SlicingProfileSelection) {
        self.plate = plate
        self.sources = sources
        self.profiles = profiles
    }
}

extension [PlateObject] {
    /// The objects of [copies], in the plate's order, each with only its copies among them, in its order.
    func copiesOf(_ copies: LinkedHashSet<PlateInstanceId>) -> [PlateObject] {
        compactMap { plateObject in
            let taken = plateObject.instances.enumerated()
                .filter { copies.contains(PlateInstanceId(mesh: plateObject.mesh, instance: $0.offset)) }
                .map(\.element)
            return taken.isEmpty ? nil : plateObject.withInstances(taken)
        }
    }
}

/// copy_objects() for [request], which ends the edit of the plate begun for it:
/// [apply] takes the new objects, named after the document of the object each
/// was copied from. Returns them, or none when the engine failed, whose message
/// the plate shows.
// None too when the task is cancelled, where Kotlin throws CancellationException.
func copyObjects(
    _ inspector: PlateInspector,
    _ sceneFiles: SceneFiles,
    _ repository: PlateRepository,
    _ request: CopyRequest,
    _ count: Int,
    _ placement: CopyPlacement,
    _ apply: (PlateState, [PlateObject]) -> PlateState
) async -> [PlateObject] {
    let prefix = sceneFiles.newImportPrefix()
    let outcome = await inspector.copy(
        plate: request.plate.map { $0.placed() },
        sources: request.sources.map { $0.placed() },
        count: count,
        placement: placement,
        profiles: request.profiles,
        prefix: prefix
    )
    if Task.isCancelled {
        sceneFiles.deleteImport(prefix: prefix)
        repository.update { $0.editing = false }
        return []
    }
    let loaded: [LoadedObject] = if case .success(let success) = outcome { success.objects } else { [] }
    if loaded.isEmpty { sceneFiles.deleteImport(prefix: prefix) }
    // The copies come round after round, each in the order of the objects copied.
    let added = loaded.enumerated().map { index, copy in
        let source = request.sources[index % request.sources.count]
        return copy.toPlateObjectOf(source)
    }
    repository.update { state in
        var done = state
        done.editing = false
        if case .failure(let failure) = outcome {
            done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
            state = done
        } else if !added.isEmpty {
            state = apply(done, added)
        } else {
            state = done
        }
    }
    return added
}
